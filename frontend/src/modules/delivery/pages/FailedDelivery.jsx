import { useEffect, useMemo, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { ArrowLeft, CalendarClock, XCircle } from "lucide-react";
import PageHeader from "../../../shared/components/PageHeader";
import { getSession } from "../../../shared/utils/session";
import { TIME_SLOTS, deliveryApi, errorMessage } from "../api/deliveryApi";
import { Notice, StatusBadge, dateTime, day, money, paymentLabel, useLoad } from "../components/deliveryUi";
import "./delivery.css";

// Page 49: the driver records why a delivery failed; the owner reschedules or cancels the order.
const REASONS = ["Recipient not available", "Customer not at home", "Wrong address", "Refused", "Other"];

export default function FailedDelivery() {
  const { id } = useParams();
  const isOwner = getSession()?.role === "OWNER";
  const item = useLoad(() => (isOwner ? deliveryApi.boardItem(id) : deliveryApi.myDelivery(id)), [id, isOwner]);
  const back = isOwner ? "/staff/deliveries" : "/staff/my-deliveries";

  return (
    <>
      <PageHeader title="Failed delivery" subtitle={`Order #${id}`}>
        <Link to={back} className="dl-link">
          <ArrowLeft size={16} style={{ verticalAlign: "-3px", marginRight: 4 }} />
          {isOwner ? "Back to delivery list" : "Back to my deliveries"}
        </Link>
      </PageHeader>

      {item.error && (
        <Notice>{isOwner ? "This order is no longer on the delivery list." : "This delivery is not assigned to you."}</Notice>
      )}
      {item.loading && !item.data && <p className="dl-loading">Loading the delivery…</p>}
      {item.data && (isOwner
        ? <OwnerResolve d={item.data} orderId={id} onDone={item.reload} />
        : <DriverReport d={item.data} orderId={id} onDone={item.reload} />)}
    </>
  );
}

function DriverReport({ d, orderId, onDone }) {
  const [reason, setReason] = useState("");
  const [note, setNote] = useState("");
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState(null);
  const [done, setDone] = useState(null);
  const waiting = d.delivery_status === "ASSIGNED";

  async function submit(event) {
    event.preventDefault();
    if (!reason) {
      setError("Choose a reason.");
      return;
    }
    if (reason === "Other" && !note.trim()) {
      setError("Describe what happened.");
      return;
    }
    const text = note.trim() ? `${reason}: ${note.trim()}` : reason;
    setSaving(true);
    setError(null);
    try {
      await deliveryApi.fail(Number(orderId), text.slice(0, 255));
      setDone("Failed delivery recorded. The owner will reschedule or cancel the order.");
      onDone();
    } catch (err) {
      setError(errorMessage(err, "Could not record the failed delivery."));
    } finally {
      setSaving(false);
    }
  }

  return (
    <div className="dl-grid">
      <section className="card">
        <h2 className="dl-card-title">Delivery</h2>
        <dl className="dl-details">
          <dt>Status</dt><dd><StatusBadge status={d.delivery_status} /></dd>
          <dt>Delivery date</dt><dd>{day(d.slot_date)} · {d.time_slot}</dd>
          <dt>Recipient</dt><dd>{d.recipient_name}</dd>
          <dt>Address</dt><dd>{d.address_line}, {d.city}</dd>
          <dt>Phone</dt><dd><a className="dl-link" href={`tel:${d.recipient_phone}`}>{d.recipient_phone}</a></dd>
          <dt>Items</dt><dd>{d.items}</dd>
        </dl>
      </section>

      <section className="card">
        <h2 className="dl-card-title">What went wrong?</h2>
        <Notice tone="success">{done}</Notice>
        {!waiting && !done && (
          <Notice tone="info">
            {d.delivery_status === "FAILED"
              ? `Already recorded as failed: ${d.failure_reason || "no reason recorded"}.`
              : `This delivery was confirmed ${dateTime(d.delivered_at)}.`}
          </Notice>
        )}

        {waiting && !done && (
          <form onSubmit={submit}>
            <fieldset className="dl-fieldset">
              <legend>Reason</legend>
              <div className="dl-choice-list">
                {REASONS.map((r) => (
                  <label key={r} className={`dl-choice${reason === r ? " selected" : ""}`}>
                    <input type="radio" name="reason" value={r} checked={reason === r} onChange={() => setReason(r)} />
                    <span className="dl-choice-main"><strong>{r}</strong></span>
                  </label>
                ))}
              </div>
            </fieldset>

            <div className="dl-form-field">
              <label htmlFor="note">{reason === "Other" ? "What happened?" : "Note (optional)"}</label>
              <textarea id="note" className="input" maxLength={200} value={note} onChange={(e) => setNote(e.target.value)}
                placeholder="For example: called twice, no answer" />
            </div>

            <Notice>{error}</Notice>
            <div className="dl-actions">
              <Link to={`/staff/my-deliveries/${d.order_id}/confirm`} className="dl-link">It was delivered</Link>
              <button type="submit" className="btn btn-primary" disabled={saving}>
                {saving ? "Saving…" : "Record failed delivery"}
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

function OwnerResolve({ d, orderId, onDone }) {
  const slots = useLoad(() => deliveryApi.slots());
  const drivers = useLoad(() => deliveryApi.drivers());
  const [slotId, setSlotId] = useState("");
  const [driverId, setDriverId] = useState("");
  const [timeSlot, setTimeSlot] = useState(TIME_SLOTS[0]);
  const [cancelReason, setCancelReason] = useState("");
  const [understood, setUnderstood] = useState(false);
  const [busy, setBusy] = useState(null);
  const [error, setError] = useState(null);
  const [done, setDone] = useState(null);

  const activeDrivers = useMemo(() => (drivers.data || []).filter((x) => x.is_active), [drivers.data]);
  const failed = d.order_status === "FAILED_DELIVERY";

  // start with the earliest free date and the driver who had the order
  useEffect(() => {
    if (!slotId && slots.data?.length) setSlotId(String(slots.data[0].slot_id));
  }, [slots.data, slotId]);
  useEffect(() => {
    if (!driverId && d.driver_id) setDriverId(String(d.driver_id));
  }, [d.driver_id, driverId]);

  async function run(kind, action, message) {
    setBusy(kind);
    setError(null);
    try {
      await action();
      setDone(message);
      onDone();
    } catch (err) {
      setError(errorMessage(err, "The change could not be saved."));
    } finally {
      setBusy(null);
    }
  }

  function reschedule(event) {
    event.preventDefault();
    if (!slotId || !driverId) {
      setError("Choose a new date and a driver.");
      return;
    }
    const slot = slots.data.find((s) => String(s.slot_id) === slotId);
    run("reschedule", () => deliveryApi.reschedule(Number(orderId), Number(slotId), Number(driverId), timeSlot),
      `Rescheduled for ${day(slot?.slot_date)} (${timeSlot}). The order is out for delivery again.`);
  }

  function cancel(event) {
    event.preventDefault();
    if (!cancelReason.trim()) {
      setError("Enter a reason for cancelling.");
      return;
    }
    if (!understood) {
      setError("Tick the box to confirm the cancellation.");
      return;
    }
    run("cancel", () => deliveryApi.cancel(Number(orderId), cancelReason.trim().slice(0, 255)),
      "Order cancelled. The stock has been returned and the payment reversed.");
  }

  return (
    <>
      <Notice tone="success">{done}</Notice>
      <Notice>{error}</Notice>
      {!failed && !done && (
        <Notice tone="info">This order is not a failed delivery, so there is nothing to resolve here.</Notice>
      )}

      <div className="dl-grid">
        <section className="card">
          <h2 className="dl-card-title">Order</h2>
          <dl className="dl-details">
            <dt>Status</dt><dd><StatusBadge status={d.order_status} /></dd>
            <dt>Failed attempts</dt><dd>{d.failed_attempts || 1}</dd>
            <dt>Last reason</dt><dd>{d.last_failure_reason || "-"}</dd>
            <dt>Last driver</dt><dd>{d.driver_name || "-"}</dd>
            <dt>Delivery date</dt><dd>{day(d.slot_date)}</dd>
            <dt>Recipient</dt><dd>{d.recipient_name}</dd>
            <dt>Phone</dt><dd>{d.recipient_phone || "-"}</dd>
            <dt>City</dt><dd>{d.city || "-"}</dd>
            <dt>Payment</dt><dd>{paymentLabel(d.payment_method)}</dd>
            <dt>Order total</dt><dd>{money(d.total_amount)}</dd>
          </dl>
        </section>

        {failed && !done && (
          <div style={{ display: "grid", gap: 24 }}>
            <section className="card">
              <h2 className="dl-card-title"><CalendarClock size={18} style={{ verticalAlign: "-3px", marginRight: 8 }} />Reschedule</h2>
              <form onSubmit={reschedule}>
                <div className="dl-form-field">
                  <label htmlFor="slot">New delivery date</label>
                  {slots.data && slots.data.length === 0 ? (
                    <p className="dl-muted">No future dates have free places. Add capacity on the Delivery date capacity page first.</p>
                  ) : (
                    <select id="slot" className="input" value={slotId} onChange={(e) => setSlotId(e.target.value)}>
                      {(slots.data || []).map((s) => (
                        <option key={s.slot_id} value={s.slot_id}>{day(s.slot_date)} ({s.free_places} places left)</option>
                      ))}
                    </select>
                  )}
                </div>
                <div className="dl-form-field">
                  <label htmlFor="driver">Driver</label>
                  <select id="driver" className="input" value={driverId} onChange={(e) => setDriverId(e.target.value)}>
                    <option value="">Choose a driver</option>
                    {activeDrivers.map((x) => (
                      <option key={x.staff_id} value={x.staff_id}>{x.full_name} ({x.active_deliveries} active)</option>
                    ))}
                  </select>
                </div>
                <fieldset className="dl-fieldset">
                  <legend>Time slot</legend>
                  <div className="dl-tabs">
                    {TIME_SLOTS.map((slot) => (
                      <label key={slot} className={`dl-tab${timeSlot === slot ? " active" : ""}`}>
                        <input type="radio" name="timeSlot" className="dl-hidden-input" value={slot}
                          checked={timeSlot === slot} onChange={() => setTimeSlot(slot)} />
                        {slot}
                      </label>
                    ))}
                  </div>
                </fieldset>
                <div className="dl-actions">
                  <button type="submit" className="btn btn-primary" disabled={busy !== null || !slots.data?.length}>
                    {busy === "reschedule" ? "Rescheduling…" : "Reschedule delivery"}
                  </button>
                </div>
              </form>
            </section>

            <section className="card">
              <h2 className="dl-card-title"><XCircle size={18} style={{ verticalAlign: "-3px", marginRight: 8 }} />Cancel the order</h2>
              <form onSubmit={cancel}>
                <div className="dl-form-field">
                  <label htmlFor="cancelReason">Reason</label>
                  <textarea id="cancelReason" className="input" maxLength={200} value={cancelReason}
                    onChange={(e) => setCancelReason(e.target.value)} placeholder="For example: customer asked to cancel" />
                </div>
                <label className="dl-check">
                  <input type="checkbox" checked={understood} onChange={(e) => setUnderstood(e.target.checked)} />
                  I understand this cancels the order, returns the items to stock and refunds or voids the payment.
                </label>
                <div className="dl-actions">
                  <button type="submit" className="btn btn-primary" disabled={busy !== null}>
                    {busy === "cancel" ? "Cancelling…" : "Cancel order"}
                  </button>
                </div>
              </form>
            </section>
          </div>
        )}
      </div>
    </>
  );
}
