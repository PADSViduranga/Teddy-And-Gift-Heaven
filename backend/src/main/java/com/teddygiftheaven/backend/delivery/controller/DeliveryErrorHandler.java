package com.teddygiftheaven.backend.delivery.controller;

import java.util.Map;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

import com.teddygiftheaven.backend.delivery.service.DeliveryRuleException;

// Applies only to the delivery controller, so other modules keep their own error handling.
@RestControllerAdvice(assignableTypes = DeliveryController.class)
public class DeliveryErrorHandler {

    @ExceptionHandler(DeliveryRuleException.class)
    public ResponseEntity<Map<String, String>> rule(DeliveryRuleException e) {
        return ResponseEntity.status(HttpStatus.CONFLICT).body(Map.of("message", e.getMessage()));
    }
}
