import { useMemo, useState } from "react";
import { Link } from "react-router-dom";
import { AlertTriangle, BarChart3, Package, Search, Truck } from "lucide-react";
import PageHeader from "../../../shared/components/PageHeader";
import StatCard from "../../../shared/components/StatCard";
import { deliveryApi } from "../api/deliveryApi";
import { Notice, StatusBadge, day, paymentLabel, useLoad } from "../components/deliveryUi";
import "./delivery.css";

// Page 45 (owner): orders waiting for a driver, on the road, or back from a failed attempt.
const TABS = [
  { key: "PACKED", label: "Ready to assign" },
  { key: "OUT_FOR_DELIVERY", label: "Out for delivery" },
  { key: "FAILED_DELIVERY", label: "Failed" },
  { key: "", label: "All" },
];
const BOARD_LIMIT = 500;

function actionFor(row) {
  if (row.order_status === "PACKED") {
    return { to: `/staff/deliveries/${row.order_id}/assign`, label: "Assign driver", primary: true };
  }
  if (row.order_status === "FAILED_DELIVERY") {
    return { to: `/staff/my-deliveries/${row.order_id}/failed`, label: "Resolve", primary: true };
  }
  return { to: `/staff/my-deliveries/${row.order_id}/confirm`, label: "View", primary: false };
}

export default function DeliveryList() {
  const [tab, setTab] = useState("PACKED");
  const [query, setQuery] = useState("");
  const summary = useLoad(() => deliveryApi.summary());
  const board = useLoad(() => deliveryApi.board(tab || undefined), [tab]);

  const counts = useMemo(
    () => Object.fromEntries((summary.data || []).map((row) => [row.order_status, Number(row.orders)])),
    [summary.data],
  );
  const total = Object.values(counts).reduce((sum, value) => sum + value, 0);

  const rows = useMemo(() => {
    const text = query.trim().toLowerCase();
    const list = board.data || [];
    if (!text) return list;
    return list.filter((row) =>
      [row.order_id, row.recipient_name, row.city, row.driver_name]
        .some((value) => String(value ?? "").toLowerCase().includes(text)));
  }, [board.data, query]);

  return (
    <>
      <PageHeader title="Delivery list" subtitle="Assign packed orders, follow deliveries on the road and resolve failed ones.">
        <Link to="/staff/deliveries/stats" className="btn btn-primary dl-btn-sm">
          <BarChart3 size={16} style={{ verticalAlign: "-3px", marginRight: 6 }} />
          Delivery statistics
        </Link>
      </PageHeader>

      <Notice>{summary.error}</Notice>
      <div className="stats">
        <StatCard label="Ready to assign" value={counts.PACKED ?? 0} hint="Packed and waiting for a driver" icon={Package} />
        <StatCard label="Out for delivery" value={counts.OUT_FOR_DELIVERY ?? 0} hint="With a driver now" icon={Truck} />
        <StatCard label="Failed deliveries" value={counts.FAILED_DELIVERY ?? 0} hint="Reschedule or cancel" icon={AlertTriangle} />
      </div>

      <section className="card">
        <div className="dl-toolbar">
          <div className="dl-tabs" role="tablist" aria-label="Filter by status">
            {TABS.map((t) => (
              <button key={t.key || "all"} type="button" role="tab" aria-selected={tab === t.key}
                className={`dl-tab${tab === t.key ? " active" : ""}`} onClick={() => setTab(t.key)}>
                {t.label}
                <span className="dl-tab-count">{t.key ? counts[t.key] ?? 0 : total}</span>
              </button>
            ))}
          </div>
          <label className="dl-search">
            <Search size={16} aria-hidden="true" />
            <input className="input" type="search" value={query} onChange={(e) => setQuery(e.target.value)}
              placeholder="Search order, recipient, city or driver" aria-label="Search deliveries" />
          </label>
        </div>

        <Notice>{board.error}</Notice>
        {board.loading && <p className="dl-loading">Loading deliveries…</p>}

        {!board.loading && !board.error && (
          <div className="table-wrap">
            <table className="table">
              <thead>
                <tr>
                  <th>Order</th><th>Delivery date</th><th>Time slot</th><th>Recipient</th><th>City</th>
                  <th>Driver</th><th>Payment</th><th>Status</th><th aria-label="Action" />
                </tr>
              </thead>
              <tbody>
                {rows.length === 0 && (
                  <tr><td colSpan={9} className="dl-muted">
                    {query ? "No deliveries match your search." : "Nothing here right now."}
                  </td></tr>
                )}
                {rows.map((row) => {
                  const action = actionFor(row);
                  return (
                    <tr key={row.order_id}>
                      <td><strong>#{row.order_id}</strong></td>
                      <td>{day(row.slot_date)}</td>
                      <td>{row.time_slot || <span className="dl-muted">Not set</span>}</td>
                      <td>{row.recipient_name}<div className="dl-sub">{row.recipient_phone}</div></td>
                      <td>{row.city}</td>
                      <td>{row.driver_name || <span className="dl-muted">Not assigned</span>}</td>
                      <td>{paymentLabel(row.payment_method)}</td>
                      <td>
                        <StatusBadge status={row.order_status} />
                        {Number(row.failed_attempts) > 0 && (
                          <div className="dl-sub">
                            {row.failed_attempts} failed attempt{Number(row.failed_attempts) > 1 ? "s" : ""}
                          </div>
                        )}
                      </td>
                      <td>
                        <Link to={action.to} className={action.primary ? "btn btn-primary dl-btn-sm" : "dl-link"}>
                          {action.label}
                        </Link>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}

        {board.data?.length === BOARD_LIMIT && (
          <p className="dl-footnote">Showing the first {BOARD_LIMIT}. Pick a status or search to narrow the list.</p>
        )}
      </section>
    </>
  );
}
