package com.dr;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.atomic.AtomicLong;

public class OrdersApiServer {
    private static final AtomicLong ROOT_REQUESTS = new AtomicLong(0);
    private static final AtomicLong HEALTH_REQUESTS = new AtomicLong(0);

    public static void main(String[] args) throws IOException {
        int port = Integer.parseInt(System.getenv().getOrDefault("PORT", "8080"));
        String region = System.getenv().getOrDefault("AWS_REGION", "us-east-1");
        String version = System.getenv().getOrDefault("APP_VERSION", "dev");

        HttpServer server = HttpServer.create(new InetSocketAddress("0.0.0.0", port), 0);

        server.createContext("/", exchange -> {
            long count = ROOT_REQUESTS.incrementAndGet();
            String html = "<!doctype html><html><head><title>orders-api DR</title></head>"
                + "<body><h1>orders-api (" + region + ")</h1>"
                + "<p>Version: " + version + " | Requests: " + count + "</p>"
                + "<p><a href='/healthz'>/healthz</a> | <a href='/metrics'>/metrics</a></p>"
                + "</body></html>";
            send(exchange, 200, "text/html; charset=utf-8", html);
        });

        server.createContext("/healthz", exchange -> {
            HEALTH_REQUESTS.incrementAndGet();
            send(exchange, 200, "text/plain; charset=utf-8", "OK\n");
        });

        server.createContext("/metrics", exchange -> {
            String body = "# HELP orders_http_requests_total Total HTTP requests served\n"
                + "# TYPE orders_http_requests_total counter\n"
                + "orders_http_requests_total{region=\"" + region + "\",route=\"root\"} " + ROOT_REQUESTS.get() + "\n"
                + "orders_http_requests_total{region=\"" + region + "\",route=\"healthz\"} " + HEALTH_REQUESTS.get() + "\n";
            send(exchange, 200, "text/plain; version=0.0.4; charset=utf-8", body);
        });

        server.start();
        System.out.println("orders-api listening on 0.0.0.0:" + port + " region=" + region);
    }

    private static void send(HttpExchange exchange, int status, String contentType, String body) throws IOException {
        byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().set("Content-Type", contentType);
        exchange.sendResponseHeaders(status, bytes.length);
        try (OutputStream os = exchange.getResponseBody()) {
            os.write(bytes);
        }
    }
}