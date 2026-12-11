# Claude 011 — customers, orders and one quote per order (roadmap F1/F2, E4)

Owner decision 2026-12-11: Claude works on the app while Codex is away.
Reference: plan PDF #16 (customer card), #18 (customer → order →
documents), #54–#55 (one branded quote with a drawing per item), #63/#64
(one cutting plan for the order), #81 (order stages); release-plan 1.0
(«زبائن: سجل زبائن، طلبياتهم») and the client's core request (choose
company/system → design → invoice + cut sheet, for a whole order).

## Deliver
1. Schema 6: customers, orders (stage), order_items (design + location,
   ordered), order_quotes (immutable versions). Migration 5→6 keeps data.
2. Repositories with Arabic refusals; a design in an order cannot be
   deleted; an order with an issued quote cannot be deleted.
3. Order quote: every design priced in one quote (area / cost-plus / fixed
   per item), services, discount/tax/rounding, frozen snapshots, versions;
   PDF with a drawing, size, quantity and price per item, no cost/profit.
4. «المواد والقص للطلبية كاملة» opens production with all the order's
   designs selected.
5. Backup format 6 includes customers/orders/order quotes; older files
   restore only when no orders exist.
6. Tests: repositories, migration, backup, pricing, PDF text, 390 px flow.
