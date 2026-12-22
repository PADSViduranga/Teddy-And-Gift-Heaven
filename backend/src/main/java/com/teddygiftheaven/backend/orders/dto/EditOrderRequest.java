package com.teddygiftheaven.backend.orders.dto;

import jakarta.validation.constraints.*;

public record EditOrderRequest(

    @NotNull
    @Positive
    Long recipientId,

    @NotNull
    @Positive
    Long slotId,

    @Size(max = 255)
    String giftMessage

) {}
