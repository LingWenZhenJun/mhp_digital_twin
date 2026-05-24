package com.mhp.digitaltwin.repository;

import com.mhp.digitaltwin.model.AiDecisionLog;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;
import java.util.List;

@Repository
public interface AiDecisionLogRepository extends JpaRepository<AiDecisionLog, Long> {
    // Сортуємо від найновіших до найстаріших
    List<AiDecisionLog> findAllByOrderByDecisionTimeDesc();
}