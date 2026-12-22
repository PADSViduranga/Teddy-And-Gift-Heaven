package com.teddygiftheaven.backend.orders.dto;

import java.time.LocalDate;

public record DeliveryCapacityResponse(
    Long slotId,
    LocalDate slotDate,
    int capacity,
    int bookedCount,
    int remainingCapacity,
    boolean available
) {}
