package com.mhp.digitaltwin.model;

import jakarta.persistence.*;
import java.math.BigDecimal;
import java.time.LocalDateTime;

@Entity
@Table(name = "facilities")
public class Facility {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private String name;

    public enum FacilityCategory { LINE_SLAUGHTER, LINE_PROCESSING, LINE_PACKAGING, LINE_BACKUP, WH_CARCASS, WH_PROCESSED, WH_FINISHED, TRUCK, STORE }
    @Enumerated(EnumType.STRING)
    private FacilityCategory category;

    public enum EquipmentStatus {
        OPERATIONAL,
        BROKEN,
        AIR_RAID_STOP,
        MANUAL_STOP // Впевніться, що цей рядок є!
    }
    @Enumerated(EnumType.STRING)
    private EquipmentStatus status;

    @Column(name = "production_capacity_kg_hour") private Integer productionCapacityKgHour;
    @Column(name = "max_capacity_kg") private Integer maxCapacityKg;
    @Column(name = "current_load_kg") private Integer currentLoadKg;
    @Column(name = "current_temp") private BigDecimal currentTemp;
    @Column(name = "current_humidity") private BigDecimal currentHumidity;
    @Column(name = "last_status_update") private LocalDateTime lastStatusUpdate;

    // --- Повні Getters та Setters ---
    public Long getId() { return id; } public void setId(Long id) { this.id = id; }
    public String getName() { return name; } public void setName(String name) { this.name = name; }
    public FacilityCategory getCategory() { return category; } public void setCategory(FacilityCategory category) { this.category = category; }
    public EquipmentStatus getStatus() { return status; } public void setStatus(EquipmentStatus status) { this.status = status; }
    public Integer getProductionCapacityKgHour() { return productionCapacityKgHour; } public void setProductionCapacityKgHour(Integer p) { this.productionCapacityKgHour = p; }
    public Integer getMaxCapacityKg() { return maxCapacityKg; } public void setMaxCapacityKg(Integer m) { this.maxCapacityKg = m; }
    public Integer getCurrentLoadKg() { return currentLoadKg; } public void setCurrentLoadKg(Integer c) { this.currentLoadKg = c; }
    public BigDecimal getCurrentTemp() { return currentTemp; } public void setCurrentTemp(BigDecimal c) { this.currentTemp = c; }
    public BigDecimal getCurrentHumidity() { return currentHumidity; } public void setCurrentHumidity(BigDecimal c) { this.currentHumidity = c; }
    public LocalDateTime getLastStatusUpdate() { return lastStatusUpdate; } public void setLastStatusUpdate(LocalDateTime l) { this.lastStatusUpdate = l; }
}