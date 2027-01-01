package com.teddygiftheaven.backend.delivery.dto;

// Owner moves a failed order to a new delivery date, driver and time slot.
public record RescheduleRequest(Long slotId, Long driverId, String timeSlot) {
}
