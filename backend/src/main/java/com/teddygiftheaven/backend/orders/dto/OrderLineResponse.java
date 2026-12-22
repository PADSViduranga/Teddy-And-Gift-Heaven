package com.teddygiftheaven.backend.orders.dto;

import java.math.BigDecimal;

public record OrderLineResponse(
    Long orderItemId,
    Long productId,
    String productName,
    int quantity,
    BigDecimal unitPrice,
    BigDecimal lineTotal
) {}
