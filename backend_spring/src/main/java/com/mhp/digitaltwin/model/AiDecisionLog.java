package com.mhp.digitaltwin.model;

import jakarta.persistence.*;
import java.math.BigDecimal;
import java.time.LocalDateTime;

@Entity
@Table(name = "ai_decisions_log")
public class AiDecisionLog {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "facility_id")
    private Long facilityId;

    @Column(name = "event_trigger")
    private String eventTrigger;

    @Column(name = "action_taken")
    private String actionTaken;

    @Column(name = "estimated_saved_uah")
    private BigDecimal estimatedSavedUah;

    @Column(name = "decision_time")
    private LocalDateTime decisionTime;

    // Getters
    public Long getId() { return id; }
    public Long getFacilityId() { return facilityId; }
    public String getEventTrigger() { return eventTrigger; }
    public String getActionTaken() { return actionTaken; }
    public BigDecimal getEstimatedSavedUah() { return estimatedSavedUah; }
    public LocalDateTime getDecisionTime() { return decisionTime; }
}