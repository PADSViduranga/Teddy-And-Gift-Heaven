import { useState } from "react";
import { Link, useParams } from "react-router-dom";
import { ArrowLeft, Banknote, Gift, MapPin, Package, Phone } from "lucide-react";
import PageHeader from "../../../shared/components/PageHeader";
import { getSession } from "../../../shared/utils/session";
import { deliveryApi, errorMessage } from "../api/deliveryApi";
import { Notice, StatusBadge, dateTime, day, money, paymentLabel, useLoad } from "../components/deliveryUi";
import "./delivery.css";

// Page 48: the assigned driver confirms the hand-over; the owner sees the delivery read-only.
export default function ConfirmDelivery() {
  const { id } = useParams();
  const isOwner = getSession()?.role === "OWNER";
  const item = useLoad(() => (isOwner ? deliveryApi.boardItem(id) : deliveryApi.myDelivery(id)), [id, isOwner]);
  const back = isOwner ? "/staff/deliveries" : "/staff/my-deliveries";

  return (
    <>
      <PageHeader title="Confirm delivery" subtitle={`Order #${id}`}>
        <Link to={back} className="dl-link">
          <ArrowLeft size={16} style={{ verticalAlign: "-3px", marginRight: 4 }} />
          {isOwner ? "Back to delivery list" : "Back to my deliveries"}
        </Link>
      </PageHeader>

      {item.error && (
        <Notice>{isOwner ? "This delivery is no longer on the delivery list." : "This delivery is not assigned to you."}</Notice>
      )}
      {item.loading && !item.data && <p className="dl-loading">Loading the delivery…</p>}
      {item.data && (isOwner ? <OwnerView d={item.data} /> : <DriverConfirm d={item.data} orderId={id} onDone={item.reload} />)}
    </>
  );
}

function OwnerView({ d }) {
  return (
    <div className="dl-grid">
      <section className="card">
        <h2 className="dl-card-title">Delivery</h2>
        <dl className="dl-details">
          <dt>Status</dt><dd><StatusBadge status={d.order_status} /></dd>
          <dt>Driver</dt><dd>{d.driver_name || "Not assigned"}</dd>
          <dt>Delivery date</dt><dd>{day(d.slot_date)}</dd>
          <dt>Time slot</dt><dd>{d.time_slot || "-"}</dd>
          <dt>Assigned at</dt><dd>{dateTime(d.assigned_at)}</dd>
          <dt>Recipient</dt><dd>{d.recipient_name}</dd>
          <dt>Phone</dt><dd>{d.recipient_phone || "-"}</dd>
          <dt>City</dt><dd>{d.city || "-"}</dd>
          <dt>Payment</dt><dd>{paymentLabel(d.payment_method)}</dd>
          <dt>Order total</dt><dd>{money(d.total_amount)}</dd>
        </dl>
      </section>
      <section className="card">
        <h2 className="dl-card-title">Hand-over</h2>
        {d.order_status === "FAILED_DELIVERY" ? (
          <>
            <Notice tone="info">The last attempt failed: {d.last_failure_reason || "no reason recorded"}.</Notice>
            <Link to={`/staff/my-deliveries/${d.order_id}/failed`} className="btn btn-primary dl-btn-sm">Reschedule or cancel</Link>
          </>
        ) : (
          <p className="dl-muted">Only the assigned driver can confirm the hand-over. This page updates once they do.</p>
        )}
      </section>
    </div>
  );
}

function DriverConfirm({ d, orderId, onDone }) {
  const due = Number(d.cash_to_collect || 0);
  const [cash, setCash] = useState("");
  const [handed, setHanded] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState(null);
  const [done, setDone] = useState(null);
  const waiting = d.delivery_status === "ASSIGNED";
  const change = due > 0 && cash !== "" && Number(cash) > due ? Number(cash) - due : 0;

  async function submit(event) {
    event.preventDefault();
    if (due > 0 && (cash === "" || Number(cash) < due)) {
      setError(`Enter the cash you collected. It must be at least ${money(due)}.`);
      return;
    }
    if (!handed) {
      setError("Tick the box to confirm you handed the gift to the recipient.");
      return;
    }
    setSaving(true);
    setError(null);
    try {
      await deliveryApi.confirm(Number(orderId), due > 0 ? Number(cash) : null);
      setDone(due > 0 ? `Delivery confirmed and ${money(cash)} cash recorded.` : "Delivery confirmed.");
      onDone();
    } catch (err) {
      setError(errorMessage(err, "Could not confirm the delivery."));
    } finally {
      setSaving(false);
    }
  }

  return (
    <div className="dl-grid">
      <section className="card dl-delivery">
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
          <p><Package size={16} aria-hidden="true" />{d.items}</p>
          {d.gift_message && <p className="dl-gift"><Gift size={16} aria-hidden="true" />"{d.gift_message}"</p>}
        </div>
        <div className={`dl-cash${due > 0 && waiting ? " due" : ""}`}>
          {due > 0 ? <>Collect <strong>{money(due)}</strong> in cash</> : "Already paid. No cash to collect."}
        </div>
      </section>

      <section className="card">
        <h2 className="dl-card-title">Confirm the hand-over</h2>
        <Notice tone="success">{done}</Notice>

        {!waiting && !done && (
          <Notice tone="info">
            {d.delivery_status === "DELIVERED"
              ? `This delivery was confirmed ${dateTime(d.delivered_at)}.`
              : `This delivery was marked as failed: ${d.failure_reason || "no reason recorded"}.`}
          </Notice>
        )}

        {waiting && !done && (
          <form onSubmit={submit}>
            {due > 0 && (
              <div className="dl-form-field">
                <label htmlFor="cash"><Banknote size={16} style={{ verticalAlign: "-3px", marginRight: 6 }} />Cash collected (Rs)</label>
                <input id="cash" className="input" type="number" inputMode="decimal" min="0" step="0.01"
                  value={cash} onChange={(e) => setCash(e.target.value)} placeholder={Number(due).toFixed(2)} />
                {change > 0 && <span className="dl-change">Give back {money(change)} in change.</span>}
              </div>
            )}

            <label className="dl-check">
              <input type="checkbox" checked={handed} onChange={(e) => setHanded(e.target.checked)} />
              I handed the gift to {d.recipient_name}.
            </label>

            <Notice>{error}</Notice>
            <div className="dl-actions">
              <Link to={`/staff/my-deliveries/${d.order_id}/failed`} className="dl-link">Report a problem instead</Link>
              <button type="submit" className="btn btn-primary" disabled={saving}>
                {saving ? "Confirming…" : "Confirm delivery"}
              </button>
            </div>
          </form>
        )}

        {(done || !waiting) && (
          <div className="dl-actions">
            <Link to="/staff/my-deliveries" className="btn btn-primary dl-btn-sm">Back to my deliveries</Link>
          </div>
        )}
      </section>
    </div>
  );
}
