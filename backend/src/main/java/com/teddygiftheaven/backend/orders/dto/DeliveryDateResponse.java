package com.teddygiftheaven.backend.orders.dto;

import java.time.LocalDate;

public record DeliveryDateResponse(
    Long slotId,
    LocalDate slotDate,
    boolean available
) {}
