package com.mhp.digitaltwin.controller;

import com.mhp.digitaltwin.model.ProductBatch;
import com.mhp.digitaltwin.repository.ProductBatchRepository;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/batches")
@CrossOrigin(origins = "*")
public class ProductBatchController {

    private final ProductBatchRepository repository;

    public ProductBatchController(ProductBatchRepository repository) {
        this.repository = repository;
    }

    @GetMapping
    public List<ProductBatch> getAll() {
        return repository.findAll();
    }

    @PostMapping
    public ProductBatch create(@RequestBody Map<String, String> body) {
        ProductBatch newBatch = new ProductBatch();
        newBatch.setBatchName(body.getOrDefault("batchName", "Нова партія"));
        newBatch.setVolumeKg(Integer.parseInt(body.getOrDefault("volumeKg", "0")));
        newBatch.setColorCode(body.getOrDefault("colorCode", "#FFA500"));
        newBatch.setState(ProductBatch.MeatState.CARCASS); // Початковий стан

        // Задаємо термін придатності за замовчуванням (наприклад, 48 годин)
        newBatch.setSpoilageDate(LocalDateTime.now().plusHours(48));
        return repository.save(newBatch);
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<Void> delete(@PathVariable Long id) {
        if (repository.existsById(id)) {
            repository.deleteById(id);
            return ResponseEntity.ok().build();
        }
        return ResponseEntity.notFound().build();
    }
}