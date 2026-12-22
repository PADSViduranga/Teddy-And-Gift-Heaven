package com.teddygiftheaven.backend.orders.dto;

import jakarta.validation.constraints.*;
import java.time.LocalDate;

public record DeliveryCapacityRequest(

    @NotNull
    @FutureOrPresent
    LocalDate slotDate,

    @NotNull
    @Positive
    Integer capacity

) {}
