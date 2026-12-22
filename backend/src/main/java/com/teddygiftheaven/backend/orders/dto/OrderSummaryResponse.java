package com.teddygiftheaven.backend.orders.dto;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;

public record OrderSummaryResponse(
    Long orderId,
    Long customerId,
    String buyerName,
    String recipientName,
    Long slotId,
    LocalDate deliveryDate,
    String status,
    BigDecimal totalAmount,
    int priorityScore,
    LocalDateTime createdAt
) {}
