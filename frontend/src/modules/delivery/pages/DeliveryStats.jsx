import { useMemo, useState } from "react";
import { CheckCircle2, Clock, Percent, Truck, XCircle } from "lucide-react";
import PageHeader from "../../../shared/components/PageHeader";
import StatCard from "../../../shared/components/StatCard";
import { deliveryApi } from "../api/deliveryApi";
import { Notice, day, useLoad } from "../components/deliveryUi";
import "./delivery.css";

// Page 51 (owner): delivery totals, a daily chart, the main failure reasons and the driver ranking.
const RANGES = [14, 30, 90];

function isoDay(date) {
  return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;
}

// one entry per calendar day, so days without deliveries still appear on the axis
function fillDays(rows, days) {
  const byDay = Object.fromEntries((rows || []).map((r) => [String(r.day).slice(0, 10), r]));
  const out = [];
  const today = new Date();
  for (let i = days - 1; i >= 0; i--) {
    const d = new Date(today.getFullYear(), today.getMonth(), today.getDate() - i);
    const key = isoDay(d);
    const row = byDay[key];
    out.push({ day: key, delivered: Number(row?.delivered || 0), failed: Number(row?.failed || 0) });
  }
  return out;
}

function DailyChart({ rows, days }) {
  const series = useMemo(() => fillDays(rows, days), [rows, days]);
  const max = Math.max(1, ...series.map((s) => s.delivered + s.failed));
  const labelEvery = days <= 14 ? 2 : days <= 30 ? 5 : 15;
  const total = series.reduce((sum, s) => sum + s.delivered + s.failed, 0);

  if (total === 0) {
    return <p className="dl-muted">No deliveries in the last {days} days.</p>;
  }

  return (
    <>
      <div className="dl-chart-max">Highest day: {max.toLocaleString()} deliveries</div>
      <div className="dl-chart" role="img"
        aria-label={`Delivered and failed deliveries per day over the last ${days} days`}>
        {series.map((s) => (
          <div key={s.day} className="dl-col" title={`${day(s.day)}: ${s.delivered} delivered, ${s.failed} failed`}>
            {s.delivered > 0 && <div className="dl-seg dl-seg-delivered" style={{ height: `${(100 * s.delivered) / max}%` }} />}
            {s.failed > 0 && <div className="dl-seg dl-seg-failed" style={{ height: `${(100 * s.failed) / max}%` }} />}
          </div>
        ))}
      </div>
      <div className="dl-chart-x" aria-hidden="true">
        {series.map((s, i) => (
          <span key={s.day}>{(series.length - 1 - i) % labelEvery === 0 ? day(s.day).replace(/ \d{4}$/, "") : ""}</span>
        ))}
      </div>
    </>
  );
}

export default function DeliveryStats() {
  const [days, setDays] = useState(30);
  const stats = useLoad(() => deliveryApi.stats(days), [days]);
  const s = stats.data;

  const summary = useMemo(() => {
    const totals = Object.fromEntries((s?.totals || []).map((t) => [t.status, Number(t.deliveries)]));
    const delivered = totals.DELIVERED || 0;
    const failed = totals.FAILED || 0;
    const drivers = s?.drivers || [];
    const onTime = drivers.reduce((sum, d) => sum + Number(d.on_time || 0), 0);
    const deliveredByDrivers = drivers.reduce((sum, d) => sum + Number(d.delivered || 0), 0);
    return {
      total: Object.values(totals).reduce((sum, v) => sum + v, 0),
      delivered,
      failed,
      successRate: delivered + failed > 0 ? Math.round((1000 * delivered) / (delivered + failed)) / 10 : null,
      onTimeRate: deliveredByDrivers > 0 ? Math.round((1000 * onTime) / deliveredByDrivers) / 10 : null,
    };
  }, [s]);

  const reasons = s?.reasons || [];
  const reasonTotal = reasons.reduce((sum, r) => sum + Number(r.failures), 0);
  const reasonMax = Math.max(1, ...reasons.map((r) => Number(r.failures)));

  return (
    <>
      <PageHeader title="Delivery statistics" subtitle="How deliveries are going overall, day by day, and by driver." />

      <Notice>{stats.error}</Notice>
      {stats.loading && !s && <p className="dl-loading">Loading statistics…</p>}

      {s && (
        <>
          <div className="stats">
            <StatCard label="Total deliveries" value={summary.total.toLocaleString()} hint="All time" icon={Truck} />
            <StatCard label="Delivered" value={summary.delivered.toLocaleString()} icon={CheckCircle2} />
            <StatCard label="Failed" value={summary.failed.toLocaleString()} hint="Latest attempt failed" icon={XCircle} />
            <StatCard label="Success rate" value={summary.successRate === null ? "-" : `${summary.successRate}%`}
              hint="Delivered out of delivered and failed" icon={Percent} />
            <StatCard label="On-time rate" value={summary.onTimeRate === null ? "-" : `${summary.onTimeRate}%`}
              hint="Delivered on or before the date" icon={Clock} />
          </div>

          <section className="card">
            <div className="dl-chart-head">
              <h2 className="dl-card-title" style={{ margin: 0 }}>Deliveries per day</h2>
              <div className="dl-legend">
                <span><i style={{ background: "var(--success)" }} />Delivered</span>
                <span><i style={{ background: "var(--danger)" }} />Failed</span>
              </div>
              <div className="dl-tabs" role="tablist" aria-label="Date range">
                {RANGES.map((r) => (
                  <button key={r} type="button" role="tab" aria-selected={days === r}
                    className={`dl-tab${days === r ? " active" : ""}`} onClick={() => setDays(r)}>
                    {r} days
                  </button>
                ))}
              </div>
            </div>
            {stats.loading ? <p className="dl-loading">Loading…</p> : <DailyChart rows={s.daily} days={days} />}
          </section>

          <div className="dl-two">
            <section className="card">
              <h2 className="dl-card-title">Top failure reasons</h2>
              {reasons.length === 0 && <p className="dl-muted">No failed deliveries recorded.</p>}
              <div className="dl-reasons">
                {reasons.map((r) => (
                  <div key={r.reason} className="dl-reason-row">
                    <span>{r.reason}</span>
                    <div className="dl-bar"><span style={{ width: `${(100 * Number(r.failures)) / reasonMax}%` }} /></div>
                    <strong>
                      {Number(r.failures).toLocaleString()}
                      <span className="dl-muted"> ({Math.round((100 * Number(r.failures)) / reasonTotal)}%)</span>
                    </strong>
                  </div>
                ))}
              </div>
            </section>

            <section className="card">
              <h2 className="dl-card-title">Driver ranking</h2>
              <div className="table-wrap">
                <table className="table">
                  <thead><tr><th>#</th><th>Driver</th><th>Delivered</th><th>Failed</th><th>On time</th></tr></thead>
                  <tbody>
                    {(s.drivers || []).map((d, i) => (
                      <tr key={d.staff_id}>
                        <td>{i + 1}</td>
                        <td><strong>{d.full_name}</strong></td>
                        <td>{Number(d.delivered).toLocaleString()}</td>
                        <td>{Number(d.failed).toLocaleString()}</td>
                        <td>{d.on_time_pct === null || d.on_time_pct === undefined ? "-" : `${d.on_time_pct}%`}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </section>
          </div>
        </>
      )}
    </>
  );
}
