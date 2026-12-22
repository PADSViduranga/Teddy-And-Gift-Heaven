package com.teddygiftheaven.backend.orders.dto;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.util.List;

public record PlaceOrderRequest(

    @NotNull
    @Positive
    Long recipientId,

    @NotNull
    @Positive
    Long slotId,

    @Size(max = 255)
    String giftMessage,

    @NotEmpty
    @Size(max = 100)
    List<@NotNull @Valid OrderItemRequest> items,

    @NotBlank
    @Pattern(regexp = "BANK_TRANSFER|CASH_ON_DELIVERY")
    String paymentMethod

) {}
