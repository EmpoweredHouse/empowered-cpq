# The demonstration

The steps a presenter follows on Kestrow's installation, <https://ehos.kestrow.empowered.house/>:
one inquiry read, priced, estimated, sent and accepted in sales, the accepted quote crossing to
field service as an event, the order there, and the arrow between the two applications in EHOS's
console. Kestrow & Sons is an invented company; every person and figure is made up. It takes about
ten minutes.

## Before

Once, a day or less before ([docs/quoting.md](quoting.md), "Loading the demonstration", says how):

- the installation's events are on, and the versions of `kestrow-sales` that publish
  `kestrow-sales.order_handed_over.v1` and of `kestrow-field-service` that subscribe to it are
  promoted to production, with the publication and the subscription approved;
- `kestrow-sales` is fresh there, and field service's load has run
  (`mix kestrow_field_service.load --until handover`), then sales' load
  (`mix kestrow_sales.load_demo`), so the pipeline shows KQ-0129 to KQ-0151, KQ-0129's order is
  KO-0091, and the inquiry typed live, KQ-0152, becomes KO-0093;
- someone who manages people at EHOS has agreed to `people: read` for the environment, or the
  pages show roles where the design shows names ([docs/people.md](people.md));
- the presenter is signed in to the console, and to sales as Ruth Ellison (estimator, and field
  service's `sales_coordinator`), and has field service's planner role there too, in a second
  tab;
- Calder Vale's inquiry is at hand to paste (`KestrowSales.Demo.typed_inquiry/0`).

## The script

1. **The console.** Open <https://ehos.kestrow.empowered.house/>, then `kestrow-sales` among the
   applications, and open it. The pipeline: quotes by where each stands, KQ-0129 handed over.
2. **The inquiry.** **New inquiry**, paste Calder Vale's email, **Read inquiry**. The reader
   fills the form from the customer's words, each value with the words it came from; the
   catalogue's rules check the line and price it without a person: KQ-0152, 12 FD60
   double-leaf doorsets.
3. **The site and the estimate.** Open the quote. **Confirm site and dates** with what the
   inquiry gave (Leeds LS2, 11 to 29 January 2027), then **Check installation window**: sales
   asks field service, as Ruth Ellison, when it could install. The estimate is recorded on the
   quote, estimated, not confirmed.
4. **Send.** **Send quote**, then **Send quote** on the send page. Nothing is emailed: the
   quote is recorded sent, valid for 14 days, and its promise of an answer starts.
5. **Accepted.** **Record acceptance**. Say what happens: the acceptance hands the quote over in
   the same step. Sales records the order and publishes it as one event,
   `kestrow-sales.order_handed_over.v1`; it calls nothing and waits for nothing. The step
   *Hand over to field service* shows *Handed over*. For a moment the order may say *Field
   service has not taken the order yet*: **Refresh**.
6. **The order in field service.** In the second tab, field service's **Inbox**: KQ-0152's
   order is at the top, numbered KO-0093, taken once from its inbox. Back in sales, **Refresh**:
   the order shows KO-0093, its stage, the window, the kit and the crew, read from field service
   as Ruth Ellison and never kept in sales.
7. **The arrow.** In the console, **Landscape**, the environment `production`: `kestrow-sales`
   publishes `order_handed_over`, and the arrow goes to `kestrow-field-service`, which reads it,
   granted. Open the event: its fields, approved as the application's authority, as any
   capability is.

## If something goes wrong

- **Field service never takes the order**: the event waits on the bus until field service's
  inbox takes it, and nothing is retried by hand. `ehosctl logs kestrow-sales --env production`
  and `ehosctl logs kestrow-field-service --env production` say whether the relay published it
  and the inbox took it.
- **The estimate fails**: field service did not answer, and nothing is recorded; ask again.
- **The reader is slow**: the phrase reader reads after 12 seconds, so the inquiry is read all
  the same ([docs/quoting.md](quoting.md), "The reader").
