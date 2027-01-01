import DeliveryList from "./pages/DeliveryList";
import AssignDriver from "./pages/AssignDriver";
import MyDeliveries from "./pages/MyDeliveries";
import ConfirmDelivery from "./pages/ConfirmDelivery";
import FailedDelivery from "./pages/FailedDelivery";
import Drivers from "./pages/Drivers";
import DeliveryStats from "./pages/DeliveryStats";

// Member 8's pages. Paths must match shared/layout/menus.js.
export default [
  { path: "/staff/deliveries", element: <DeliveryList /> },
  { path: "/staff/deliveries/stats", element: <DeliveryStats /> },
  { path: "/staff/deliveries/:id/assign", element: <AssignDriver /> },
  { path: "/staff/my-deliveries", element: <MyDeliveries /> },
  { path: "/staff/my-deliveries/:id/confirm", element: <ConfirmDelivery /> },
  { path: "/staff/my-deliveries/:id/failed", element: <FailedDelivery /> },
  { path: "/staff/drivers", element: <Drivers /> },
];
