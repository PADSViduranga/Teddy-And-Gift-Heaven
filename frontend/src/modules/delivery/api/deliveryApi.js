import client from "../../../shared/api/client";

const data = (request) => request.then((response) => response.data);

// Calls for Member 8's delivery pages. Role checks are done by the backend.
export const deliveryApi = {
  // owner
  board: (status) => data(client.get("/delivery/board", { params: status ? { status } : {} })),
  summary: () => data(client.get("/delivery/board/summary")),
  boardItem: (orderId) => data(client.get(`/delivery/board/${orderId}`)),
  drivers: () => data(client.get("/delivery/drivers")),
  slots: () => data(client.get("/delivery/slots")),
  failures: () => data(client.get("/delivery/failures")),
  stats: (days = 14) => data(client.get("/delivery/stats", { params: { days } })),
  assign: (orderId, driverId, timeSlot) =>
    data(client.post("/delivery/assign", { orderId, driverId, timeSlot })),
  reschedule: (orderId, slotId, driverId, timeSlot) =>
    data(client.post(`/delivery/${orderId}/reschedule`, { slotId, driverId, timeSlot })),
  cancel: (orderId, reason) => data(client.post(`/delivery/${orderId}/cancel`, { reason })),

  // driver
  myDeliveries: (active = false) => data(client.get("/delivery/my", { params: { active } })),
  myDelivery: (orderId) => data(client.get(`/delivery/my/${orderId}`)),
  confirm: (orderId, cashCollected) =>
    data(client.post(`/delivery/${orderId}/confirm`, { cashCollected })),
  fail: (orderId, reason) => data(client.post(`/delivery/${orderId}/fail`, { reason })),
};

// The time slots a driver can be given.
export const TIME_SLOTS = ["09:00-12:00", "12:00-15:00", "15:00-18:00"];

// A rule refused by the database comes back as 409 with the procedure's own message.
export function errorMessage(error, fallback = "Something went wrong. Please try again.") {
  return error?.response?.data?.message || fallback;
}
