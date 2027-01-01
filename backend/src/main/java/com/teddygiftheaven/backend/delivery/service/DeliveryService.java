package com.teddygiftheaven.backend.delivery.service;

import java.sql.SQLException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

import org.springframework.dao.DataAccessException;
import org.springframework.stereotype.Service;

import com.teddygiftheaven.backend.delivery.dto.AssignRequest;
import com.teddygiftheaven.backend.delivery.dto.ConfirmRequest;
import com.teddygiftheaven.backend.delivery.dto.ReasonRequest;
import com.teddygiftheaven.backend.delivery.dto.RescheduleRequest;
import com.teddygiftheaven.backend.delivery.repository.DeliveryRepository;

@Service
public class DeliveryService {

    private static final Set<String> BOARD_STATUSES = Set.of("PACKED", "OUT_FOR_DELIVERY", "FAILED_DELIVERY");
    private static final String BUSINESS_RULE_STATE = "45000";

    private final DeliveryRepository repository;

    public DeliveryService(DeliveryRepository repository) {
        this.repository = repository;
    }

    public List<Map<String, Object>> board(String status) {
        if (status != null && !BOARD_STATUSES.contains(status)) {
            throw new DeliveryRuleException("Unknown delivery board status: " + status);
        }
        return repository.board(status, 500);
    }

    public List<Map<String, Object>> boardCounts() {
        return repository.boardCounts();
    }

    public Map<String, Object> boardItem(long orderId) {
        return repository.boardItem(orderId);
    }

    public List<Map<String, Object>> drivers() {
        return repository.drivers();
    }

    public List<Map<String, Object>> openSlots() {
        return repository.openSlots();
    }

    public List<Map<String, Object>> failures() {
        return repository.failures(200);
    }

    public Map<String, Object> stats(int days) {
        if (days != 14 && days != 30 && days != 90) {
            throw new DeliveryRuleException("Choose 14, 30 or 90 days.");
        }
        Map<String, Object> stats = new LinkedHashMap<>();
        stats.put("totals", repository.statusTotals());
        stats.put("daily", repository.daily(days));
        stats.put("drivers", repository.driverPerformance());
        stats.put("reasons", repository.failureReasons());
        return stats;
    }

    public List<Map<String, Object>> myDeliveries(long driverId, boolean activeOnly) {
        return repository.myDeliveries(driverId, activeOnly);
    }

    public Map<String, Object> myDelivery(long driverId, long orderId) {
        return repository.myDelivery(driverId, orderId);
    }

    public void assign(long ownerId, AssignRequest request) {
        call(ownerId, "{CALL sp_assign_driver(?, ?, ?)}",
            request.orderId(), request.driverId(), request.timeSlot());
    }

    public void reschedule(long ownerId, long orderId, RescheduleRequest request) {
        call(ownerId, "{CALL sp_reschedule_delivery(?, ?, ?, ?)}",
            orderId, request.slotId(), request.driverId(), request.timeSlot());
    }

    public void cancel(long ownerId, long orderId, ReasonRequest request) {
        call(ownerId, "{CALL sp_cancel_failed_delivery(?, ?, ?)}", orderId, ownerId, request.reason());
    }

    public void confirm(long driverId, long orderId, ConfirmRequest request) {
        call(driverId, "{CALL sp_confirm_delivery(?, ?, ?)}", orderId, driverId, request.cashCollected());
    }

    public void fail(long driverId, long orderId, ReasonRequest request) {
        call(driverId, "{CALL sp_fail_delivery(?, ?, ?)}", orderId, driverId, request.reason());
    }

    // a SIGNAL from a procedure becomes a rule error for the page; any other database error is left as it is
    private void call(long userId, String sql, Object... args) {
        try {
            repository.callAs(userId, sql, args);
        } catch (DataAccessException e) {
            if (e.getMostSpecificCause() instanceof SQLException cause
                    && BUSINESS_RULE_STATE.equals(cause.getSQLState())) {
                throw new DeliveryRuleException(cause.getMessage());
            }
            throw e;
        }
    }
}
