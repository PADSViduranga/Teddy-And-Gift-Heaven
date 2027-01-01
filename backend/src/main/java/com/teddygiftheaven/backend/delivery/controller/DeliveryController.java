package com.teddygiftheaven.backend.delivery.controller;

import java.util.List;
import java.util.Map;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import com.teddygiftheaven.backend.delivery.dto.AssignRequest;
import com.teddygiftheaven.backend.delivery.dto.ConfirmRequest;
import com.teddygiftheaven.backend.delivery.dto.ReasonRequest;
import com.teddygiftheaven.backend.delivery.dto.RescheduleRequest;
import com.teddygiftheaven.backend.delivery.service.DeliveryService;

// Role checks for these URLs are in SecurityConfig; the user id always comes from the login token.
@RestController
@RequestMapping("/api/delivery")
public class DeliveryController {

    private final DeliveryService service;

    public DeliveryController(DeliveryService service) {
        this.service = service;
    }

    // owner: pages 45, 46, 49, 50, 51

    @GetMapping("/board")
    public List<Map<String, Object>> board(@RequestParam(required = false) String status) {
        return service.board(status);
    }

    @GetMapping("/board/summary")
    public List<Map<String, Object>> boardSummary() {
        return service.boardCounts();
    }

    @GetMapping("/board/{orderId}")
    public Map<String, Object> boardItem(@PathVariable long orderId) {
        return found(service.boardItem(orderId));
    }

    @GetMapping("/drivers")
    public List<Map<String, Object>> drivers() {
        return service.drivers();
    }

    @GetMapping("/slots")
    public List<Map<String, Object>> openSlots() {
        return service.openSlots();
    }

    @GetMapping("/failures")
    public List<Map<String, Object>> failures() {
        return service.failures();
    }

    @GetMapping("/stats")
    public Map<String, Object> stats(@RequestParam(defaultValue = "14") int days) {
        return service.stats(days);
    }

    @PostMapping("/assign")
    public Map<String, String> assign(@AuthenticationPrincipal Jwt jwt, @RequestBody AssignRequest request) {
        service.assign(userId(jwt), request);
        return done("Driver assigned. The order is out for delivery.");
    }

    @PostMapping("/{orderId}/reschedule")
    public Map<String, String> reschedule(@AuthenticationPrincipal Jwt jwt, @PathVariable long orderId,
                                          @RequestBody RescheduleRequest request) {
        service.reschedule(userId(jwt), orderId, request);
        return done("Delivery rescheduled.");
    }

    @PostMapping("/{orderId}/cancel")
    public Map<String, String> cancel(@AuthenticationPrincipal Jwt jwt, @PathVariable long orderId,
                                      @RequestBody ReasonRequest request) {
        service.cancel(userId(jwt), orderId, request);
        return done("Order cancelled. Stock and payment have been reversed.");
    }

    // driver: pages 47, 48

    @GetMapping("/my")
    public List<Map<String, Object>> myDeliveries(@AuthenticationPrincipal Jwt jwt,
                                                  @RequestParam(defaultValue = "false") boolean active) {
        return service.myDeliveries(userId(jwt), active);
    }

    @GetMapping("/my/{orderId}")
    public Map<String, Object> myDelivery(@AuthenticationPrincipal Jwt jwt, @PathVariable long orderId) {
        return found(service.myDelivery(userId(jwt), orderId));
    }

    @PostMapping("/{orderId}/confirm")
    public Map<String, String> confirm(@AuthenticationPrincipal Jwt jwt, @PathVariable long orderId,
                                       @RequestBody ConfirmRequest request) {
        service.confirm(userId(jwt), orderId, request);
        return done("Delivery confirmed.");
    }

    @PostMapping("/{orderId}/fail")
    public Map<String, String> fail(@AuthenticationPrincipal Jwt jwt, @PathVariable long orderId,
                                    @RequestBody ReasonRequest request) {
        service.fail(userId(jwt), orderId, request);
        return done("Failed delivery recorded.");
    }

    private static long userId(Jwt jwt) {
        return Long.parseLong(jwt.getSubject());
    }

    private static Map<String, Object> found(Map<String, Object> row) {
        if (row == null) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Delivery not found");
        }
        return row;
    }

    private static Map<String, String> done(String message) {
        return Map.of("message", message);
    }
}
