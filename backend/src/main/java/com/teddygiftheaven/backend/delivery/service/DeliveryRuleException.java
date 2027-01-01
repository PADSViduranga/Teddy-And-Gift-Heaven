package com.teddygiftheaven.backend.delivery.service;

// A delivery rule refused the request; the message comes from the stored procedure.
public class DeliveryRuleException extends RuntimeException {

    public DeliveryRuleException(String message) {
        super(message);
    }
}
