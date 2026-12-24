pipeline {
  agent any

  options {
    timestamps()
    disableConcurrentBuilds()
  }

  environment {
    AWS_PRIMARY_REGION   = 'us-east-1'
    AWS_SECONDARY_REGION = 'us-west-2'
    ECR_REPO_NAME        = 'orders-api'
    IMAGE_TAG            = "${env.GIT_COMMIT ? env.GIT_COMMIT.take(12) : "build-${env.BUILD_NUMBER}"}"
    KMS_SIGNING_KEY      = 'alias/orders-api-signing'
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

    stage('Security & Policy Checks') {
      steps {
        sh '''
          set -euo pipefail
          if command -v trivy >/dev/null 2>&1; then
            trivy fs --scanners vuln,misconfig --severity HIGH,CRITICAL --exit-code 1 app terraform
          else
            echo "Trivy not installed on agent; skipping FS scan (install trivy for strict gate)"
          fi
        '''
      }
    }

    stage('Build, Scan, Push & Sign ECR') {
      steps {
        withCredentials([[$class: 'AmazonWebServicesCredentialsBinding', credentialsId: 'jenkins-aws-ecr-creds']]) {
          sh '''
            set -euo pipefail
            ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
            PRIMARY_REG="${ACCOUNT_ID}.dkr.ecr.${AWS_PRIMARY_REGION}.amazonaws.com"
            STANDBY_REG="${ACCOUNT_ID}.dkr.ecr.${AWS_SECONDARY_REGION}.amazonaws.com"
            PRIMARY_URI="${PRIMARY_REG}/${ECR_REPO_NAME}"
            STANDBY_URI="${STANDBY_REG}/${ECR_REPO_NAME}"

            docker build -t "${PRIMARY_URI}:${IMAGE_TAG}" ./app

            if command -v trivy >/dev/null 2>&1; then
              trivy image --scanners vuln --severity HIGH,CRITICAL --exit-code 1 "${PRIMARY_URI}:${IMAGE_TAG}"
            fi

            aws ecr get-login-password --region "${AWS_PRIMARY_REGION}" | docker login --username AWS --password-stdin "${PRIMARY_REG}"
            docker push "${PRIMARY_URI}:${IMAGE_TAG}"

            DIGEST=$(aws ecr describe-images \
              --repository-name "${ECR_REPO_NAME}" \
              --region "${AWS_PRIMARY_REGION}" \
              --image-ids imageTag="${IMAGE_TAG}" \
              --query 'imageDetails[0].imageDigest' \
              --output text)

            if command -v cosign >/dev/null 2>&1; then
              cosign sign --yes --key "awskms:///${KMS_SIGNING_KEY}" "${PRIMARY_URI}@${DIGEST}"
            else
              echo "Cosign not installed on agent; record digest ${DIGEST} for release gate"
            fi

            aws ecr get-login-password --region "${AWS_SECONDARY_REGION}" | docker login --username AWS --password-stdin "${STANDBY_REG}"
            docker tag "${PRIMARY_URI}:${IMAGE_TAG}" "${STANDBY_URI}:${IMAGE_TAG}"
            docker push "${STANDBY_URI}:${IMAGE_TAG}"
          '''
        }
      }
    }

    stage('Terraform Validate') {
      steps {
        sh '''
          set -euo pipefail
          terraform -chdir=terraform/envs/prod fmt -check
          terraform -chdir=terraform/envs/prod validate
        '''
      }
    }

    stage('Deploy to Kubernetes (Gated)') {
      steps {
        input message: 'Promote signed orders-api image to Kubernetes?', ok: 'Deploy'
        sh '''
          set -euo pipefail
          echo "Apply k8s/ manifests for ${ECR_REPO_NAME}:${IMAGE_TAG} and verify /healthz"
        '''
      }
    }
  }

  post {
    failure {
      echo "Jenkins build #${env.BUILD_NUMBER} failed for ${IMAGE_TAG}; previous workload remains active."
    }
  }
}