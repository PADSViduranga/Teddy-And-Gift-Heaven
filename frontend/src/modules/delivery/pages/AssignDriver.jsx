import { useMemo, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { ArrowLeft } from "lucide-react";
import PageHeader from "../../../shared/components/PageHeader";
import { TIME_SLOTS, deliveryApi, errorMessage } from "../api/deliveryApi";
import { Notice, StatusBadge, day, money, paymentLabel, useLoad } from "../components/deliveryUi";
import "./delivery.css";

// Page 46 (owner): give a packed order a driver and a time slot.
function todayIso() {
  const t = new Date();
  return `${t.getFullYear()}-${String(t.getMonth() + 1).padStart(2, "0")}-${String(t.getDate()).padStart(2, "0")}`;
}

export default function AssignDriver() {
  const { id } = useParams();
  const order = useLoad(() => deliveryApi.boardItem(id), [id]);
  const drivers = useLoad(() => deliveryApi.drivers());
  const [driverId, setDriverId] = useState(null);
  const [timeSlot, setTimeSlot] = useState(TIME_SLOTS[0]);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState(null);
  const [done, setDone] = useState(null);

  // active drivers, least busy first
  const activeDrivers = useMemo(() => (drivers.data || [])
    .filter((d) => d.is_active)
    .sort((a, b) => Number(a.active_deliveries) - Number(b.active_deliveries) || a.full_name.localeCompare(b.full_name)),
  [drivers.data]);
  // marked only when one driver has fewer active deliveries than every other driver
  const leastBusy = activeDrivers.length > 1
    && Number(activeDrivers[0].active_deliveries) < Number(activeDrivers[1].active_deliveries)
    ? activeDrivers[0].staff_id : null;

  const o = order.data;
  const canAssign = o?.order_status === "PACKED" && !done;
  const pastDate = o?.slot_date && String(o.slot_date).slice(0, 10) < todayIso();

  async function submit(event) {
    event.preventDefault();
    if (!driverId) {
      setError("Choose a driver first.");
      return;
    }
    setSaving(true);
    setError(null);
    try {
      await deliveryApi.assign(Number(id), driverId, timeSlot);
      const name = activeDrivers.find((d) => d.staff_id === driverId)?.full_name || "The driver";
      setDone(`${name} will deliver order #${id} in the ${timeSlot} slot. The order is now out for delivery.`);
      order.reload();
      drivers.reload();
    } catch (err) {
      setError(errorMessage(err, "Could not assign the driver."));
    } finally {
      setSaving(false);
    }
  }

  return (
    <>
      <PageHeader title="Assign driver" subtitle={`Order #${id}`}>
        <Link to="/staff/deliveries" className="dl-link">
          <ArrowLeft size={16} style={{ verticalAlign: "-3px", marginRight: 4 }} />
          Back to delivery list
        </Link>
      </PageHeader>

      <Notice>{order.error}</Notice>
      <Notice tone="success">{done}</Notice>
      {o && o.order_status !== "PACKED" && !done && (
        <Notice tone="info">This order is not waiting for a driver, so it can't be assigned here.</Notice>
      )}
      {order.loading && !o && <p className="dl-loading">Loading the order…</p>}

      {o && (
        <div className="dl-grid">
          <section className="card">
            <h2 className="dl-card-title">Order details</h2>
            <dl className="dl-details">
              <dt>Status</dt><dd><StatusBadge status={o.order_status} /></dd>
              <dt>Delivery date</dt>
              <dd>
                {day(o.slot_date)}
                {pastDate && o.order_status === "PACKED" && <div className="dl-sub dl-warn-text">This date has already passed.</div>}
              </dd>
              <dt>Recipient</dt><dd>{o.recipient_name}</dd>
              <dt>Phone</dt><dd>{o.recipient_phone || "-"}</dd>
              <dt>City</dt><dd>{o.city || "-"}</dd>
              <dt>Payment</dt><dd>{paymentLabel(o.payment_method)}</dd>
              <dt>Order total</dt><dd>{money(o.total_amount)}</dd>
              <dt>Priority</dt><dd>{o.priority_score ?? "-"}</dd>
              {o.driver_name && (<><dt>Driver</dt><dd>{o.driver_name} ({o.time_slot})</dd></>)}
              {Number(o.failed_attempts) > 0 && (
                <><dt>Failed attempts</dt><dd>{o.failed_attempts}<div className="dl-sub">{o.last_failure_reason}</div></dd></>
              )}
            </dl>
          </section>

          <section className="card">
            <form onSubmit={submit}>
              <fieldset className="dl-fieldset" disabled={!canAssign}>
                <legend>Driver</legend>
                <Notice>{drivers.error}</Notice>
                {drivers.loading && !drivers.data && <p className="dl-loading">Loading drivers…</p>}
                {drivers.data && activeDrivers.length === 0 && <p className="dl-muted">There are no active drivers.</p>}
                <div className="dl-choice-list">
                  {activeDrivers.map((d) => (
                    <label key={d.staff_id} className={`dl-choice${driverId === d.staff_id ? " selected" : ""}`}>
                      <input type="radio" name="driver" value={d.staff_id}
                        checked={driverId === d.staff_id} onChange={() => setDriverId(d.staff_id)} />
                      <span className="dl-choice-main">
                        <strong>
                          {d.full_name}
                          {d.staff_id === leastBusy && <span className="dl-badge dl-success">Least busy</span>}
                        </strong>
                        <span className="dl-sub">
                          {d.vehicle_no} · {d.active_deliveries} active · {d.on_time_pct ?? "-"}% on time
                        </span>
                      </span>
                    </label>
                  ))}
                </div>
              </fieldset>

              <fieldset className="dl-fieldset" disabled={!canAssign}>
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

              <Notice>{error}</Notice>
              <div className="dl-actions">
                <Link to="/staff/deliveries" className="dl-link">{done ? "Back to delivery list" : "Cancel"}</Link>
                {!done && (
                  <button type="submit" className="btn btn-primary" disabled={!canAssign || saving || !driverId}>
                    {saving ? "Assigning…" : "Assign driver"}
                  </button>
                )}
              </div>
            </form>
          </section>
        </div>
      )}
    </>
  );
}
