package com.mhp.digitaltwin.repository;

import com.mhp.digitaltwin.model.Facility;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

@Repository
public interface FacilityRepository extends JpaRepository<Facility, Long> {
    // Тут Spring автоматично згенерує методи findAll(), findById(), save() тощо.
}