import { useMemo, useState } from "react";
import { Clock, Truck, Users } from "lucide-react";
import PageHeader from "../../../shared/components/PageHeader";
import StatCard from "../../../shared/components/StatCard";
import { deliveryApi } from "../api/deliveryApi";
import { Notice, useLoad } from "../components/deliveryUi";
import "./delivery.css";

// Page 50 (owner): drivers, their current load and their delivery record from v_driver_performance.
const SORTS = {
  name: { label: "Name", compare: (a, b) => a.full_name.localeCompare(b.full_name) },
  onTime: { label: "On-time rate", compare: (a, b) => Number(b.on_time_pct ?? -1) - Number(a.on_time_pct ?? -1) },
  deliveries: { label: "Total deliveries", compare: (a, b) => Number(b.deliveries) - Number(a.deliveries) },
  active: { label: "On the road now", compare: (a, b) => Number(b.active_deliveries) - Number(a.active_deliveries) },
};

function rateTone(pct) {
  if (pct >= 90) return "good";
  if (pct >= 75) return "fair";
  return "poor";
}

export default function Drivers() {
  const [sort, setSort] = useState("name");
  const drivers = useLoad(() => deliveryApi.drivers());

  const { rows, activeCount, onRoad, averageOnTime } = useMemo(() => {
    const list = [...(drivers.data || [])];
    const active = list.filter((d) => d.is_active);
    const rated = list.filter((d) => d.on_time_pct !== null && d.on_time_pct !== undefined);
    const delivered = rated.reduce((sum, d) => sum + Number(d.delivered), 0);
    const onTime = rated.reduce((sum, d) => sum + Number(d.on_time), 0);
    return {
      rows: list.sort(SORTS[sort].compare),
      activeCount: active.length,
      onRoad: list.reduce((sum, d) => sum + Number(d.active_deliveries), 0),
      // weighted by deliveries, so a driver with few deliveries does not skew the team figure
      averageOnTime: delivered > 0 ? Math.round((1000 * onTime) / delivered) / 10 : null,
    };
  }, [drivers.data, sort]);

  return (
    <>
      <PageHeader title="Drivers" subtitle="Who is on the road, and how each driver's deliveries have gone." />

      <Notice>{drivers.error}</Notice>
      <div className="stats">
        <StatCard label="Active drivers" value={activeCount} hint={`${rows.length} drivers in total`} icon={Users} />
        <StatCard label="On the road now" value={onRoad} hint="Deliveries assigned and not yet done" icon={Truck} />
        <StatCard label="Team on-time rate" value={averageOnTime === null ? "-" : `${averageOnTime}%`}
          hint="Delivered on or before the delivery date" icon={Clock} />
      </div>

      <section className="card">
        <div className="dl-toolbar">
          <p className="dl-muted" style={{ margin: 0 }}>Driver accounts are added or deactivated from staff accounts.</p>
          <label className="dl-sort">
            Sort by
            <select className="input" value={sort} onChange={(e) => setSort(e.target.value)}>
              {Object.entries(SORTS).map(([key, s]) => <option key={key} value={key}>{s.label}</option>)}
            </select>
          </label>
        </div>

        {drivers.loading && !drivers.data && <p className="dl-loading">Loading drivers…</p>}
        {drivers.data && (
          <div className="table-wrap">
            <table className="table">
              <thead>
                <tr>
                  <th>Driver</th><th>Vehicle</th><th>Phone</th><th>Status</th><th>On the road</th>
                  <th>Deliveries</th><th>Delivered</th><th>Failed</th><th>On-time rate</th>
                </tr>
              </thead>
              <tbody>
                {rows.length === 0 && <tr><td colSpan={9} className="dl-muted">No drivers yet.</td></tr>}
                {rows.map((d) => {
                  const pct = d.on_time_pct === null || d.on_time_pct === undefined ? null : Number(d.on_time_pct);
                  return (
                    <tr key={d.staff_id}>
                      <td><strong>{d.full_name}</strong><div className="dl-sub">Staff #{d.staff_id}</div></td>
                      <td>{d.vehicle_no || "-"}<div className="dl-sub">Licence {d.licence_no || "-"}</div></td>
                      <td>{d.phone || "-"}</td>
                      <td>
                        <span className={`dl-badge ${d.is_active ? "dl-success" : "dl-muted"}`}>
                          {d.is_active ? "Active" : "Inactive"}
                        </span>
                      </td>
                      <td>{Number(d.active_deliveries).toLocaleString()}</td>
                      <td>{Number(d.deliveries).toLocaleString()}</td>
                      <td>{Number(d.delivered).toLocaleString()}</td>
                      <td>{Number(d.failed).toLocaleString()}</td>
                      <td>
                        {pct === null ? <span className="dl-muted">No deliveries yet</span> : (
                          <div className="dl-rate" title={`${d.on_time} of ${d.delivered} delivered on time`}>
                            <div className="dl-bar"><span className={rateTone(pct)} style={{ width: `${Math.min(pct, 100)}%` }} /></div>
                            <strong>{pct}%</strong>
                          </div>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </>
  );
}
