package com.mhp.digitaltwin.controller;

import com.mhp.digitaltwin.model.AiDecisionLog;
import com.mhp.digitaltwin.repository.AiDecisionLogRepository;
import org.springframework.web.bind.annotation.*;
import java.util.List;

@RestController
@RequestMapping("/api/v1/analytics")
@CrossOrigin(origins = "*")
public class AnalyticsController {

    private final AiDecisionLogRepository logRepository;

    public AnalyticsController(AiDecisionLogRepository logRepository) {
        this.logRepository = logRepository;
    }

    @GetMapping("/decisions")
    public List<AiDecisionLog> getAiDecisions() {
        return logRepository.findAllByOrderByDecisionTimeDesc();
    }
}