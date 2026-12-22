package com.teddygiftheaven.backend.orders.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;

public record OrderItemRequest(

    @NotNull
    @Positive
    @Max(9007199254740991L)
    Long productId,

    @NotNull
    @Min(1)
    @Max(1000)
    Integer quantity

) {}
