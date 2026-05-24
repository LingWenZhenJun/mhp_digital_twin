package com.mhp.digitaltwin.controller;

import com.mhp.digitaltwin.model.Facility;
import com.mhp.digitaltwin.repository.FacilityRepository;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import java.time.LocalDateTime;
import java.util.List;

@RestController
@RequestMapping("/api/v1/factory")
@CrossOrigin(origins = "*")
public class FactoryController {

    private final FacilityRepository facilityRepository;

    public FactoryController(FacilityRepository facilityRepository) {
        this.facilityRepository = facilityRepository;
    }

    @GetMapping("/facilities")
    public List<Facility> getAllFacilities() {
        return facilityRepository.findAll();
    }

    @PostMapping("/facilities")
    public Facility createFacility(@RequestBody Facility facility) {
        facility.setLastStatusUpdate(LocalDateTime.now());
        return facilityRepository.save(facility);
    }

    @PutMapping("/facilities/{id}")
    public ResponseEntity<Facility> updateFacility(@PathVariable Long id, @RequestBody Facility details) {
        return facilityRepository.findById(id)
                .map(facility -> {
                    facility.setName(details.getName());
                    facility.setCategory(details.getCategory());
                    facility.setStatus(details.getStatus());
                    facility.setCurrentTemp(details.getCurrentTemp());
                    facility.setMaxCapacityKg(details.getMaxCapacityKg());
                    facility.setCurrentLoadKg(details.getCurrentLoadKg());
                    facility.setProductionCapacityKgHour(details.getProductionCapacityKgHour());
                    facility.setCurrentHumidity(details.getCurrentHumidity());
                    facility.setLastStatusUpdate(LocalDateTime.now());
                    return ResponseEntity.ok(facilityRepository.save(facility));
                })
                .orElse(ResponseEntity.notFound().build());
    }

    @DeleteMapping("/facilities/{id}")
    public ResponseEntity<Void> deleteFacility(@PathVariable Long id) {
        if (facilityRepository.existsById(id)) {
            facilityRepository.deleteById(id);
            return ResponseEntity.ok().build();
        }
        return ResponseEntity.notFound().build();
    }
    @CrossOrigin(origins = "*", allowedHeaders = "*", methods = {RequestMethod.GET, RequestMethod.POST, RequestMethod.OPTIONS})
    @PostMapping("/facilities/{id}/status")
    public ResponseEntity<?> updateFacilityStatus(@PathVariable Long id, @RequestParam String status) {
        return facilityRepository.findById(id).map(facility -> {
            try {
                com.mhp.digitaltwin.model.Facility.EquipmentStatus newStatus =
                        com.mhp.digitaltwin.model.Facility.EquipmentStatus.valueOf(status);

                facility.setStatus(newStatus);
                facilityRepository.save(facility);
                return ResponseEntity.ok().build();

            } catch (IllegalArgumentException e) {
                return ResponseEntity.badRequest().body("Невідомий статус: " + status);
            }
        }).orElse(ResponseEntity.notFound().build());
    }
}