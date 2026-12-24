pipeline {
  agent any

  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '20'))
  }

  parameters {
    booleanParam(
      name: 'RUN_SONAR',
      defaultValue: false,
      description: 'Run SonarQube analysis and quality gate (requires SonarQube server configured in Jenkins)'
    )
    booleanParam(
      name: 'RUN_TRIVY',
      defaultValue: false,
      description: 'Run Trivy container CVE scan and publish SARIF report'
    )
    booleanParam(
      name: 'FAIL_ON_CRITICAL_CVE',
      defaultValue: false,
      description: 'Fail the build if CRITICAL CVEs are found'
    )
    booleanParam(
      name: 'PUSH_ECR',
      defaultValue: false,
      description: 'Push orders-api image to us-east-1 and us-west-2 ECR'
    )
    booleanParam(
      name: 'DEPLOY_KIND',
      defaultValue: false,
      description: 'Load image and apply k8s/ manifests to kind-dr-lab'
    )
  }

  environment {
    JAVA_HOME          = '/usr/local/Cellar/openjdk@21/21.0.8/libexec/openjdk.jdk/Contents/Home'
    MAVEN_HOME         = '/Users/rohit/tools/maven'
    PATH               = "/Users/rohit/tools/maven/bin:/usr/local/opt/openjdk@21/bin:/usr/local/bin:/usr/bin:/bin:${PATH}"
    IMAGE_NAME         = 'orders-api'
    IMAGE_LOCAL        = 'orders-api:local'
    SONAR_SERVER_NAME  = 'SonarQube-Local'
    AWS_DEFAULT_REGION = 'us-east-1'
    ECR_REGIONS        = 'us-east-1 us-west-2'
    KIND_CLUSTER       = 'dr-lab'
    TRIVY_CACHE_DIR    = '/Users/rohit/.cache/trivy'
  }

  stages {
    stage('Checkout') {
      steps {
        checkout scm
      }
    }

    stage('Build & Package App') {
      steps {
        dir('app') {
          sh 'mvn -B -DskipTests package'
        }
      }
    }

    stage('SonarQube Analysis') {
      when {
        expression { return params.RUN_SONAR }
      }
      steps {
        withSonarQubeEnv("${SONAR_SERVER_NAME}") {
          sh """
            if command -v sonar-scanner >/dev/null 2>&1; then
              sonar-scanner
            elif [ -x /Users/rohit/tools/sonar-scanner/bin/sonar-scanner ]; then
              /Users/rohit/tools/sonar-scanner/bin/sonar-scanner
            else
              echo "sonar-scanner not found in PATH or /Users/rohit/tools/sonar-scanner/bin"
              exit 1
            fi
          """
        }
      }
    }

    stage('Sonar Quality Gate') {
      when {
        expression { return params.RUN_SONAR }
      }
      steps {
        timeout(time: 5, unit: 'MINUTES') {
          waitForQualityGate abortPipeline: true
        }
      }
    }

    stage('Security & Policy Checks') {
      steps {
        sh """
          set -e
          mkdir -p reports
          test -f Jenkinsfile
          test -f k8s/deployment.yaml
          test -f k8s/service.yaml
          if command -v gitleaks >/dev/null 2>&1; then
            gitleaks detect --source . --no-git --report-format json --report-path reports/gitleaks.json || true
          else
            echo "gitleaks not installed; skipping secret scan"
          fi
        """
      }
    }

    stage('Terraform Validate') {
      steps {
        dir('terraform/envs/prod') {
          sh """
            set -e
            terraform fmt -check -recursive
            terraform init -backend=false -input=false
            terraform validate
            terraform test -filter=tests/jenkins_iam.tftest.hcl
          """
        }
      }
    }

    stage('Build, Scan, Push & Sign ECR') {
      steps {
        sh """
          set -e
          mkdir -p reports "${TRIVY_CACHE_DIR}"
          docker build -t "${IMAGE_LOCAL}" -f app/Dockerfile app
        """
        script {
          if (params.RUN_TRIVY) {
            sh """
              set -e
              if command -v trivy >/dev/null 2>&1; then
                TRIVY_BIN=trivy
              elif [ -x /Users/rohit/tools/trivy/trivy ]; then
                TRIVY_BIN=/Users/rohit/tools/trivy/trivy
              else
                echo "trivy binary not found"
                exit 1
              fi

              "\${TRIVY_BIN}" image --scanners vuln --cache-dir "${TRIVY_CACHE_DIR}" \
                --severity HIGH,CRITICAL --exit-code 0 \
                --format sarif --output reports/trivy-cve.sarif "${IMAGE_LOCAL}"

              "\${TRIVY_BIN}" image --scanners vuln --cache-dir "${TRIVY_CACHE_DIR}" \
                --severity HIGH,CRITICAL --exit-code 0 \
                --format table --output reports/trivy-cve.txt "${IMAGE_LOCAL}"
            """

            archiveArtifacts artifacts: 'reports/trivy-cve.*', fingerprint: true

            recordIssues(
              tools: [sarif(pattern: 'reports/trivy-cve.sarif', id: 'trivy-cve', name: 'Trivy CVEs')],
              qualityGates: [[threshold: 1, type: 'TOTAL', unstable: false]]
            )

            if (params.FAIL_ON_CRITICAL_CVE) {
              sh """
                set -e
                TRIVY_BIN=\$(command -v trivy || echo /Users/rohit/tools/trivy/trivy)
                "\${TRIVY_BIN}" image --scanners vuln --cache-dir "${TRIVY_CACHE_DIR}" \
                  --severity CRITICAL --exit-code 1 "${IMAGE_LOCAL}"
              """
            }
          }

          if (params.PUSH_ECR) {
            withCredentials([
              string(credentialsId: 'aws-access-key-id', variable: 'AWS_ACCESS_KEY_ID'),
              string(credentialsId: 'aws-secret-access-key', variable: 'AWS_SECRET_ACCESS_KEY')
            ]) {
              sh """
                set -e
                ACCOUNT_ID=\$(aws sts get-caller-identity --query Account --output text)
                TAG="${BUILD_NUMBER}-${GIT_COMMIT.take(7)}"
                for REGION in ${ECR_REGIONS}; do
                  REGISTRY="\${ACCOUNT_ID}.dkr.ecr.\${REGION}.amazonaws.com"
                  aws ecr get-login-password --region "\${REGION}" | docker login --username AWS --password-stdin "\${REGISTRY}"
                  docker tag "${IMAGE_LOCAL}" "\${REGISTRY}/${IMAGE_NAME}:\${TAG}"
                  docker push "\${REGISTRY}/${IMAGE_NAME}:\${TAG}"
                  if command -v cosign >/dev/null 2>&1 && [ -n "\${COSIGN_KMS_KEY:-}" ]; then
                    DIGEST=\$(aws ecr describe-images --region "\${REGION}" --repository-name "${IMAGE_NAME}" \
                      --image-ids imageTag="\${TAG}" --query 'imageDetails[0].imageDigest' --output text)
                    cosign sign --key "\${COSIGN_KMS_KEY}" "\${REGISTRY}/${IMAGE_NAME}@\${DIGEST}"
                  fi
                done
              """
            }
          }
        }
      }
    }

    stage('Deploy to Kubernetes (Gated)') {
      when {
        expression { return params.DEPLOY_KIND }
      }
      steps {
        sh """
          set -e
          kind load docker-image "${IMAGE_LOCAL}" --name "${KIND_CLUSTER}"
          kubectl --context "kind-${KIND_CLUSTER}" apply -f k8s/deployment.yaml -f k8s/service.yaml
          kubectl --context "kind-${KIND_CLUSTER}" rollout status deployment/orders-api --timeout=120s
          kubectl --context "kind-${KIND_CLUSTER}" get pods -o wide
        """
      }
    }
  }

  post {
    always {
      archiveArtifacts artifacts: 'reports/*', allowEmptyArchive: true
    }
    success {
      echo "Jenkins build #${BUILD_NUMBER} succeeded for ${GIT_COMMIT.take(11)}."
    }
    failure {
      echo "Jenkins build #${BUILD_NUMBER} failed for ${GIT_COMMIT.take(11)}; previous workload remains active."
    }
  }
}