import { useMemo, useState } from "react";
import { Link } from "react-router-dom";
import { Banknote, CheckCircle2, Gift, MapPin, Package, Phone, Truck } from "lucide-react";
import PageHeader from "../../../shared/components/PageHeader";
import StatCard from "../../../shared/components/StatCard";
import { deliveryApi } from "../api/deliveryApi";
import { Notice, StatusBadge, dateTime, day, money, todayIso, useLoad } from "../components/deliveryUi";
import "./delivery.css";

// Page 47 (driver): the driver's own deliveries only, read from the restricted view v_my_deliveries.
export default function MyDeliveries() {
  const [tab, setTab] = useState("todo");
  const list = useLoad(() => deliveryApi.myDeliveries(false));

  const { todo, history, cashDue, deliveredToday } = useMemo(() => {
    const all = list.data || [];
    const today = todayIso();
    const waiting = all
      .filter((d) => d.delivery_status === "ASSIGNED")
      .sort((a, b) => String(a.slot_date).localeCompare(String(b.slot_date)) || String(a.time_slot).localeCompare(String(b.time_slot)));
    const done = all.filter((d) => d.delivery_status !== "ASSIGNED");
    return {
      todo: waiting,
      history: done,
      cashDue: waiting.reduce((sum, d) => sum + Number(d.cash_to_collect || 0), 0),
      deliveredToday: done.filter((d) => d.delivery_status === "DELIVERED" && String(d.delivered_at || "").slice(0, 10) === today).length,
    };
  }, [list.data]);

  return (
    <>
      <PageHeader title="My deliveries" subtitle="Your route, the address for each stop and the cash to collect." />

      <Notice>{list.error}</Notice>
      <div className="stats">
        <StatCard label="To deliver" value={todo.length} hint="Assigned to you" icon={Truck} />
        <StatCard label="Cash to collect" value={money(cashDue)} hint="Cash-on-delivery orders" icon={Banknote} />
        <StatCard label="Delivered today" value={deliveredToday} hint="Confirmed hand-overs" icon={CheckCircle2} />
      </div>

      <div className="dl-toolbar">
        <div className="dl-tabs" role="tablist" aria-label="Deliveries">
          <button type="button" role="tab" aria-selected={tab === "todo"} className={`dl-tab${tab === "todo" ? " active" : ""}`}
            onClick={() => setTab("todo")}>
            To deliver<span className="dl-tab-count">{todo.length}</span>
          </button>
          <button type="button" role="tab" aria-selected={tab === "history"} className={`dl-tab${tab === "history" ? " active" : ""}`}
            onClick={() => setTab("history")}>
            History<span className="dl-tab-count">{history.length}</span>
          </button>
        </div>
      </div>

      {list.loading && !list.data && <p className="dl-loading">Loading your deliveries…</p>}

      {list.data && tab === "todo" && (
        todo.length === 0 ? (
          <section className="card dl-empty">
            <Package size={32} aria-hidden="true" />
            <p>No deliveries waiting. New ones appear here when the owner assigns them to you.</p>
          </section>
        ) : (
          <div className="dl-cards">
            {todo.map((d) => {
              const cash = Number(d.cash_to_collect || 0);
              return (
                <article key={d.order_id} className="card dl-delivery">
                  <header className="dl-delivery-head">
                    <div>
                      <strong>#{d.order_id}</strong>
                      <div className="dl-sub">{day(d.slot_date)} · {d.time_slot}</div>
                    </div>
                    <StatusBadge status={d.delivery_status} />
                  </header>

                  <div className="dl-delivery-body">
                    <p className="dl-recipient">{d.recipient_name}</p>
                    <p><MapPin size={16} aria-hidden="true" />{d.address_line}, {d.city}</p>
                    <p><Phone size={16} aria-hidden="true" /><a href={`tel:${d.recipient_phone}`}>{d.recipient_phone}</a></p>
                    <p><Package size={16} aria-hidden="true" />{d.items} ({d.item_count} item{Number(d.item_count) === 1 ? "" : "s"})</p>
                    {d.gift_message && <p className="dl-gift"><Gift size={16} aria-hidden="true" />"{d.gift_message}"</p>}
                  </div>

                  <div className={`dl-cash${cash > 0 ? " due" : ""}`}>
                    {cash > 0 ? <>Collect <strong>{money(cash)}</strong> in cash</> : "Already paid. No cash to collect."}
                  </div>

                  <footer className="dl-actions">
                    <Link to={`/staff/my-deliveries/${d.order_id}/failed`} className="dl-link">Report a problem</Link>
                    <Link to={`/staff/my-deliveries/${d.order_id}/confirm`} className="btn btn-primary dl-btn-sm">Confirm delivery</Link>
                  </footer>
                </article>
              );
            })}
          </div>
        )
      )}

      {list.data && tab === "history" && (
        <section className="card">
          <div className="table-wrap">
            <table className="table">
              <thead>
                <tr><th>Order</th><th>Delivery date</th><th>Recipient</th><th>City</th><th>Status</th><th>Details</th><th>Cash collected</th></tr>
              </thead>
              <tbody>
                {history.length === 0 && <tr><td colSpan={7} className="dl-muted">No earlier deliveries yet.</td></tr>}
                {history.map((d) => (
                  <tr key={d.delivery_id}>
                    <td><strong>#{d.order_id}</strong></td>
                    <td>{day(d.slot_date)}</td>
                    <td>{d.recipient_name}</td>
                    <td>{d.city}</td>
                    <td><StatusBadge status={d.delivery_status} /></td>
                    <td>{d.delivery_status === "FAILED" ? d.failure_reason : dateTime(d.delivered_at)}</td>
                    <td>{d.cash_collected != null ? money(d.cash_collected) : "-"}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          {history.length >= 199 && <p className="dl-footnote">Showing your most recent deliveries.</p>}
        </section>
      )}
    </>
  );
}
