package com.example.module7;

import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

/**
 * Proves the application tier can reach the private PostgreSQL database by
 * writing a visit row and reading aggregated data back on every call.
 */
@Service
public class DatabaseService {

    private static final Logger log = LoggerFactory.getLogger(DatabaseService.class);

    private final JdbcTemplate jdbc;

    public DatabaseService(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public Map<String, Object> check(InstanceMetadataService.InstanceInfo instance) {
        Map<String, Object> result = new LinkedHashMap<>();
        long start = System.nanoTime();
        try {
            String version = jdbc.queryForObject("select version()", String.class);
            String database = jdbc.queryForObject("select current_database()", String.class);

            jdbc.update("insert into app_visits (instance_id, availability_zone) values (?, ?)",
                    instance.instanceId(), instance.availabilityZone());

            Long totalVisits = jdbc.queryForObject("select count(*) from app_visits", Long.class);
            Long distinctInstances = jdbc.queryForObject(
                    "select count(distinct instance_id) from app_visits", Long.class);

            long latencyMs = (System.nanoTime() - start) / 1_000_000;
            result.put("connected", true);
            result.put("database", database);
            result.put("version", version);
            result.put("engine", "PostgreSQL");
            result.put("totalVisits", totalVisits);
            result.put("distinctInstances", distinctInstances);
            result.put("latencyMs", latencyMs);
            result.put("checkedAt", Instant.now().toString());
        } catch (Exception ex) {
            log.warn("Database check failed: {}", ex.getMessage());
            result.put("connected", false);
            result.put("engine", "PostgreSQL");
            result.put("error", ex.getMessage() == null ? ex.getClass().getSimpleName() : ex.getMessage());
            result.put("checkedAt", Instant.now().toString());
            long latencyMs = (System.nanoTime() - start) / 1_000_000;
            result.put("latencyMs", latencyMs);
        }
        return result;
    }
}
