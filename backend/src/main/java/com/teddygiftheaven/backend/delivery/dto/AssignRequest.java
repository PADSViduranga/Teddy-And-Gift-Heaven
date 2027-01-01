package com.teddygiftheaven.backend.delivery.dto;

// Owner assigns a packed order to a driver and a time slot.
public record AssignRequest(Long orderId, Long driverId, String timeSlot) {
}
