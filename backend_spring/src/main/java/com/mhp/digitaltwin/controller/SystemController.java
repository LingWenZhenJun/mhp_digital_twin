package com.mhp.digitaltwin.controller;

import com.mhp.digitaltwin.model.Facility;
import com.mhp.digitaltwin.repository.FacilityRepository;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.client.RestTemplate;
import org.springframework.http.ResponseEntity;
import org.springframework.web.client.HttpStatusCodeException;
import java.time.LocalDateTime;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/system")
@CrossOrigin(origins = "*")
public class SystemController {

    private final FacilityRepository facilityRepository;
    private final RestTemplate restTemplate = new RestTemplate();
    private final String PYTHON_BRAIN_URL = "http://python-brain:8000/optimize";

    public SystemController(FacilityRepository facilityRepository) {
        this.facilityRepository = facilityRepository;
    }

    // 1. АКТИВАЦІЯ МОЗКУ (КРОК КОНВЕЄРА)
    @PostMapping("/tick")
// Приймаємо як String, щоб уникнути помилок локалі (кома чи крапка)
    public ResponseEntity<?> triggerSystemTick(@RequestParam(defaultValue = "1.0") String demand_multiplier) {
        try {
            // Насильно замінюємо кому на крапку для Python
            String safeMultiplier = demand_multiplier.replace(",", ".");
            String pythonUrl = "http://python-brain:8000/optimize/tick?demand_multiplier=" + safeMultiplier;

            // Відправляємо безпечний запит
            ResponseEntity<String> response = restTemplate.postForEntity(pythonUrl, null, String.class);
            return ResponseEntity.ok(response.getBody());
        } catch (Exception e) {
            return ResponseEntity.internalServerError().body("Помилка: " + e.getMessage());
        }
    }

    // 2. ПОВІТРЯНА ТРИВОГА (Приймаємо JSON від Flutter)
    @PostMapping("/air-raid")
    public ResponseEntity<?> triggerAirRaid(@RequestBody Map<String, Boolean> payload) {
        try {
            Map response = restTemplate.postForObject(PYTHON_BRAIN_URL + "/air-raid", payload, Map.class);
            return ResponseEntity.ok(response);
        } catch (HttpStatusCodeException e) {
            return ResponseEntity.status(500).body(Map.of("error", e.getResponseBodyAsString()));
        } catch (Exception e) {
            return ResponseEntity.status(500).body(Map.of("error", "Збій мережі: " + e.getMessage()));
        }
    }

    // 3. СИМУЛЯЦІЯ ПОЛОМКИ
    @PostMapping("/breakdown/{facilityId}")
    public ResponseEntity<?> reportBreakdown(@PathVariable Long facilityId) {
        try {
            return facilityRepository.findById(facilityId)
                    .map(facility -> {
                        try {
                            facility.setStatus(Facility.EquipmentStatus.BROKEN);
                            facility.setLastStatusUpdate(LocalDateTime.now());
                            facilityRepository.save(facility);

                            Map<String, Object> requestToBrain = Map.of(
                                    "facility_id", facility.getId(),
                                    "facility_type", facility.getCategory() != null ? facility.getCategory() : "UNKNOWN"
                            );

                            Map response = restTemplate.postForObject(PYTHON_BRAIN_URL, requestToBrain, Map.class);
                            return ResponseEntity.ok(response);
                        } catch (HttpStatusCodeException e) {
                            return ResponseEntity.status(500).body(Map.of("error", e.getResponseBodyAsString()));
                        } catch (Exception e) {
                            return ResponseEntity.status(500).body(Map.of("error", e.getMessage()));
                        }
                    })
                    .orElse(ResponseEntity.status(404).body(Map.of("error", "Об'єкт не знайдено")));
        } catch (Exception globalE) {
            return ResponseEntity.status(500).body(Map.of("error", globalE.getMessage()));
        }
    }
}