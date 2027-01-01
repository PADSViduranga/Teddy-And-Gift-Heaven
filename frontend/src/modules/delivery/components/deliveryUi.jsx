import { useCallback, useEffect, useRef, useState } from "react";
import { errorMessage } from "../api/deliveryApi";

const STATUS = {
  PACKED: { label: "Ready to assign", tone: "info" },
  OUT_FOR_DELIVERY: { label: "Out for delivery", tone: "warning" },
  FAILED_DELIVERY: { label: "Failed", tone: "danger" },
  COMPLETED: { label: "Completed", tone: "success" },
  CANCELLED: { label: "Cancelled", tone: "muted" },
  ASSIGNED: { label: "Assigned", tone: "warning" },
  DELIVERED: { label: "Delivered", tone: "success" },
  FAILED: { label: "Failed", tone: "danger" },
};

export function StatusBadge({ status }) {
  const known = STATUS[status];
  const label = known ? known.label : String(status ?? "-").toLowerCase().replaceAll("_", " ");
  return <span className={`dl-badge dl-${known ? known.tone : "muted"}`}>{label}</span>;
}

export function Notice({ tone = "danger", children }) {
  return children ? <div className={`dl-notice dl-notice-${tone}`}>{children}</div> : null;
}

export function money(value) {
  if (value === null || value === undefined) return "-";
  return "Rs " + Number(value).toLocaleString("en-LK", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
}

// DATE values arrive as "2027-01-06"; they are read as local dates so the day never shifts
export function day(value) {
  if (!value) return "-";
  const [y, m, d] = String(value).slice(0, 10).split("-").map(Number);
  return new Date(y, m - 1, d).toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric" });
}

export function dateTime(value) {
  if (!value) return "-";
  const time = new Date(value);
  if (Number.isNaN(time.getTime())) return String(value);
  return time.toLocaleString("en-GB", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });
}

export function paymentLabel(method) {
  if (method === "CASH_ON_DELIVERY") return "Cash on delivery";
  if (method === "BANK_TRANSFER") return "Bank transfer";
  return "-";
}

// Loads data once and again whenever a dependency changes; a slower earlier request never overwrites a newer one.
export function useLoad(loader, deps = []) {
  const [state, setState] = useState({ data: null, error: null, loading: true });
  const latest = useRef(0);

  // eslint-disable-next-line react-hooks/exhaustive-deps
  const reload = useCallback(() => {
    const request = ++latest.current;
    setState((previous) => ({ ...previous, loading: true, error: null }));
    loader()
      .then((data) => {
        if (request === latest.current) setState({ data, error: null, loading: false });
      })
      .catch((error) => {
        if (request === latest.current) {
          setState({ data: null, error: errorMessage(error, "Could not load the data."), loading: false });
        }
      });
  }, deps);

  useEffect(() => {
    reload();
  }, [reload]);

  return { ...state, reload };
}

// Today's date as "2027-01-01" in the browser's time zone.
export function todayIso() {
  const t = new Date();
  return `${t.getFullYear()}-${String(t.getMonth() + 1).padStart(2, "0")}-${String(t.getDate()).padStart(2, "0")}`;
}
