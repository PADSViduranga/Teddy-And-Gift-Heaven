package com.teddygiftheaven.backend.orders.dto;

import java.math.BigDecimal;
import java.util.List;

public record OrderDetailsResponse(
    OrderSummaryResponse order,
    Recipient recipient,
    String giftMessage,
    List<OrderLineResponse> items,
    List<Payment> payments
) {

    public record Recipient(
        Long recipientId,
        String fullName,
        String phone,
        String addressLine,
        String city
    ) {}

    public record Payment(
        Long paymentId,
        String method,
        String status,
        BigDecimal amount
    ) {}

}
