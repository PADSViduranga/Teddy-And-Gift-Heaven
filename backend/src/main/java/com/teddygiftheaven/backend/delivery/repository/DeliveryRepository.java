package com.teddygiftheaven.backend.delivery.repository;

import java.sql.CallableStatement;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.ResultSetMetaData;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

@Repository
public class DeliveryRepository {

    // packed orders need action first, then failed ones, then those already on the road
    private static final String BOARD_ORDER =
        " ORDER BY FIELD(order_status, 'PACKED', 'FAILED_DELIVERY', 'OUT_FOR_DELIVERY'),"
        + " slot_date, priority_score DESC, order_id";

    private final JdbcTemplate jdbc;

    public DeliveryRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public List<Map<String, Object>> board(String status, int limit) {
        if (status == null) {
            return list("SELECT * FROM v_delivery_board" + BOARD_ORDER + " LIMIT ?", limit);
        }
        return list(
            "SELECT * FROM v_delivery_board WHERE order_status = ?" + BOARD_ORDER + " LIMIT ?", status, limit);
    }

    public List<Map<String, Object>> boardCounts() {
        return list(
            "SELECT order_status, COUNT(*) AS orders FROM v_delivery_board GROUP BY order_status");
    }

    public Map<String, Object> boardItem(long orderId) {
        List<Map<String, Object>> rows =
            list("SELECT * FROM v_delivery_board WHERE order_id = ?", orderId);
        return rows.isEmpty() ? null : rows.get(0);
    }

    public List<Map<String, Object>> drivers() {
        return list(
            "SELECT p.staff_id, p.full_name, p.vehicle_no, d.licence_no, u.phone, u.is_active,"
            + " p.deliveries, p.delivered, p.failed, p.on_time, p.on_time_pct,"
            + " (SELECT COUNT(*) FROM deliveries x WHERE x.driver_id = p.staff_id AND x.status = 'ASSIGNED')"
            + " AS active_deliveries"
            + " FROM v_driver_performance p"
            + " JOIN drivers d ON d.staff_id = p.staff_id"
            + " JOIN users u ON u.user_id = p.staff_id"
            + " ORDER BY u.is_active DESC, p.full_name");
    }

    public List<Map<String, Object>> openSlots() {
        return list(
            "SELECT slot_id, slot_date, capacity, booked_count, capacity - booked_count AS free_places"
            + " FROM delivery_slots WHERE slot_date >= CURRENT_DATE AND booked_count < capacity"
            + " ORDER BY slot_date LIMIT 60");
    }

    public List<Map<String, Object>> failures(int limit) {
        return list("SELECT * FROM v_delivery_failures ORDER BY failed_at DESC LIMIT ?", limit);
    }

    public List<Map<String, Object>> failureReasons() {
        return list(
            "SELECT reason, COUNT(*) AS failures FROM v_delivery_failures"
            + " GROUP BY reason ORDER BY failures DESC LIMIT 10");
    }

    public List<Map<String, Object>> statusTotals() {
        return list("SELECT status, COUNT(*) AS deliveries FROM deliveries GROUP BY status");
    }

    public List<Map<String, Object>> daily(int days) {
        return list(
            "SELECT DATE(assigned_at) AS day, COUNT(*) AS assigned,"
            + " SUM(status = 'DELIVERED') AS delivered, SUM(status = 'FAILED') AS failed"
            + " FROM deliveries WHERE assigned_at >= CURRENT_DATE - INTERVAL ? DAY"
            + " GROUP BY DATE(assigned_at) ORDER BY day", days - 1);
    }

    public List<Map<String, Object>> driverPerformance() {
        return list("SELECT * FROM v_driver_performance ORDER BY on_time_pct DESC, full_name");
    }

    // the restricted view filters by @app_user_id, so it is read on the same connection that sets it
    public List<Map<String, Object>> myDeliveries(long driverId, boolean activeOnly) {
        String sql = "SELECT * FROM v_my_deliveries"
            + (activeOnly ? " WHERE delivery_status = 'ASSIGNED'" : "")
            + " ORDER BY delivery_status = 'ASSIGNED' DESC, slot_date DESC, time_slot LIMIT 200";
        return asUser(driverId, con -> {
            try (PreparedStatement ps = con.prepareStatement(sql); ResultSet rs = ps.executeQuery()) {
                return rows(rs);
            }
        });
    }

    public Map<String, Object> myDelivery(long driverId, long orderId) {
        List<Map<String, Object>> found = asUser(driverId, con -> {
            try (PreparedStatement ps = con.prepareStatement("SELECT * FROM v_my_deliveries WHERE order_id = ?")) {
                ps.setLong(1, orderId);
                try (ResultSet rs = ps.executeQuery()) {
                    return rows(rs);
                }
            }
        });
        return found.isEmpty() ? null : found.get(0);
    }

    // runs a stored procedure as the given user so the audit triggers record who made the change
    public void callAs(long userId, String call, Object... args) {
        asUser(userId, con -> {
            try (CallableStatement cs = con.prepareCall(call)) {
                for (int i = 0; i < args.length; i++) {
                    cs.setObject(i + 1, args[i]);
                }
                cs.execute();
            }
            return null;
        });
    }

    private <T> T asUser(long userId, SqlWork<T> work) {
        return jdbc.execute((ConnectionCallback<T>) con -> {
            try (PreparedStatement set = con.prepareStatement("SET @app_user_id = ?")) {
                set.setLong(1, userId);
                set.execute();
            }
            try {
                return work.run(con);
            } finally {
                // pooled connections are reused, so the user is always cleared
                try (Statement reset = con.createStatement()) {
                    reset.execute("SET @app_user_id = NULL");
                }
            }
        });
    }

    // DATE columns are sent as plain dates (2027-01-06) so the time zone cannot shift the day
    private List<Map<String, Object>> list(String sql, Object... args) {
        List<Map<String, Object>> rows = jdbc.queryForList(sql, args);
        for (Map<String, Object> row : rows) {
            row.replaceAll((column, v) -> value(v));
        }
        return rows;
    }

    private static Object value(Object v) {
        return v instanceof java.sql.Date date ? date.toLocalDate() : v;
    }

    private static List<Map<String, Object>> rows(ResultSet rs) throws SQLException {
        ResultSetMetaData md = rs.getMetaData();
        int columns = md.getColumnCount();
        List<Map<String, Object>> out = new ArrayList<>();
        while (rs.next()) {
            Map<String, Object> row = new LinkedHashMap<>();
            for (int i = 1; i <= columns; i++) {
                row.put(md.getColumnLabel(i), value(rs.getObject(i)));
            }
            out.add(row);
        }
        return out;
    }

    @FunctionalInterface
    private interface SqlWork<T> {
        T run(Connection con) throws SQLException;
    }
}
