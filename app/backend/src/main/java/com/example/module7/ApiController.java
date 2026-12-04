package com.example.module7;

import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api")
public class ApiController {

    private final InstanceMetadataService metadata;
    private final DatabaseService database;

    public ApiController(InstanceMetadataService metadata, DatabaseService database) {
        this.metadata = metadata;
        this.database = database;
    }

    /** Used by the ALB target group health check. */
    @GetMapping("/health")
    public Map<String, Object> health() {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("status", "UP");
        body.put("service", "module7-app");
        body.put("checkedAt", Instant.now().toString());
        return body;
    }

    /** Identity of the instance that answered this request. */
    @GetMapping("/instance")
    public Map<String, Object> instance() {
        InstanceMetadataService.InstanceInfo info = metadata.current();
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("instanceId", info.instanceId());
        body.put("availabilityZone", info.availabilityZone());
        body.put("hostname", info.hostname());
        body.put("privateIp", info.privateIp());
        body.put("environment", info.environment());
        body.put("runtime", "Java " + System.getProperty("java.version") + " (Spring Boot)");
        body.put("servedAt", Instant.now().toString());
        return body;
    }

    /** Live read/write check against the private PostgreSQL database. */
    @GetMapping("/db")
    public Map<String, Object> database() {
        return database.check(metadata.current());
    }
}
