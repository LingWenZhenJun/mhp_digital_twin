package com.mhp.digitaltwin.model;

import jakarta.persistence.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "product_batches")
public class ProductBatch {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "batch_name") private String batchName;
    @Column(name = "volume_kg") private Integer volumeKg;
    @Column(name = "color_code") private String colorCode;

    // ОСЬ ВИНУВАТЕЦЬ! Додано IN_TRANSIT та DELIVERED
    public enum MeatState { CARCASS, PROCESSED, PACKAGED, IN_TRANSIT, DELIVERED, SOLD, SPOILED }
    @Enumerated(EnumType.STRING)
    private MeatState state;

    @Column(name = "current_facility_id") private Integer currentFacilityId;
    @Column(name = "ticks_in_stage") private Integer ticksInStage;

    @Column(name = "production_date") private LocalDateTime productionDate;
    @Column(name = "spoilage_date") private LocalDateTime spoilageDate;

    // Додайте ці поля до інших змінних у класі
    @Column(name = "total_ticks")
    private Integer totalTicks;

    @Column(name = "history_log", columnDefinition = "TEXT")
    private String historyLog;

    // Не забудьте додати Getters та Setters для них, або використовуйте @Data (Lombok)
    public Integer getTotalTicks() { return totalTicks; }
    public void setTotalTicks(Integer totalTicks) { this.totalTicks = totalTicks; }

    public String getHistoryLog() { return historyLog; }
    public void setHistoryLog(String historyLog) { this.historyLog = historyLog; }

    // --- Getters and Setters ---
    public Long getId() { return id; } public void setId(Long id) { this.id = id; }
    public String getBatchName() { return batchName; } public void setBatchName(String b) { this.batchName = b; }
    public Integer getVolumeKg() { return volumeKg; } public void setVolumeKg(Integer v) { this.volumeKg = v; }
    public String getColorCode() { return colorCode; } public void setColorCode(String c) { this.colorCode = c; }
    public MeatState getState() { return state; } public void setState(MeatState s) { this.state = s; }
    public Integer getCurrentFacilityId() { return currentFacilityId; } public void setCurrentFacilityId(Integer c) { this.currentFacilityId = c; }
    public Integer getTicksInStage() { return ticksInStage; } public void setTicksInStage(Integer t) { this.ticksInStage = t; }
    public LocalDateTime getProductionDate() { return productionDate; } public void setProductionDate(LocalDateTime p) { this.productionDate = p; }
    public LocalDateTime getSpoilageDate() { return spoilageDate; } public void setSpoilageDate(LocalDateTime s) { this.spoilageDate = s; }
}