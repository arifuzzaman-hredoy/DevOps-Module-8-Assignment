package com.example.module7;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.Instant;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

/**
 * Reads instance identity from the EC2 Instance Metadata Service (IMDSv2).
 * Results are cached briefly so that a page load does not hammer IMDS.
 */
@Service
public class InstanceMetadataService {

    private static final Logger log = LoggerFactory.getLogger(InstanceMetadataService.class);
    private static final String BASE = "http://169.254.169.254/latest";
    private static final Duration CACHE_TTL = Duration.ofMinutes(5);

    private final HttpClient http = HttpClient.newBuilder()
            .connectTimeout(Duration.ofSeconds(2))
            .build();

    private final String environment;

    private volatile InstanceInfo cached;
    private volatile Instant cachedAt = Instant.EPOCH;

    public InstanceMetadataService(@Value("${APP_ENVIRONMENT:unknown}") String environment) {
        this.environment = environment;
    }

    public InstanceInfo current() {
        if (cached != null && Instant.now().isBefore(cachedAt.plus(CACHE_TTL))) {
            return cached;
        }

        String instanceId = value("meta-data/instance-id", "local-instance");
        String az = value("meta-data/placement/availability-zone", "local-az");
        String hostname = value("meta-data/local-hostname", "localhost");
        String privateIp = value("meta-data/local-ipv4", "127.0.0.1");

        cached = new InstanceInfo(instanceId, az, hostname, privateIp, environment);
        cachedAt = Instant.now();
        return cached;
    }

    private String value(String path, String fallback) {
        try {
            String token = fetchToken();
            HttpRequest request = HttpRequest.newBuilder()
                    .uri(URI.create(BASE + "/" + path))
                    .timeout(Duration.ofSeconds(2))
                    .header("X-aws-ec2-metadata-token", token)
                    .GET()
                    .build();
            HttpResponse<String> response = http.send(request, HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() == 200 && !response.body().isBlank()) {
                return response.body().trim();
            }
        } catch (Exception ex) {
            log.debug("IMDS not available for {}: {}", path, ex.getMessage());
        }
        return fallback;
    }

    private String fetchToken() throws Exception {
        HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create(BASE + "/api/token"))
                .timeout(Duration.ofSeconds(2))
                .header("X-aws-ec2-metadata-token-ttl-seconds", "21600")
                .PUT(HttpRequest.BodyPublishers.noBody())
                .build();
        HttpResponse<String> response = http.send(request, HttpResponse.BodyHandlers.ofString());
        if (response.statusCode() != 200) {
            throw new IllegalStateException("IMDS token request failed with " + response.statusCode());
        }
        return response.body();
    }

    public record InstanceInfo(String instanceId, String availabilityZone, String hostname,
                               String privateIp, String environment) {
    }
}
