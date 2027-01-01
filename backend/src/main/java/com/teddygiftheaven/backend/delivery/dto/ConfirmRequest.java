package com.teddygiftheaven.backend.delivery.dto;

import java.math.BigDecimal;

// Driver confirms a hand-over; cashCollected is required for cash on delivery.
public record ConfirmRequest(BigDecimal cashCollected) {
}
