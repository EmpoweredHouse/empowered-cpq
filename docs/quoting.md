# Quoting

How an inquiry becomes a priced quote and an order: the reading, the catalogue's rules, who sees
which line, and what sales asks of field service. The contract
(`lib/kestrow_sales/contracts/quoting.ex`) and the process module
(`lib/kestrow_sales/processes/inquiry_to_order.ex`) are the specification; this page holds what
they cannot say.

## The flow

1. An estimator receives an inquiry (`receive_inquiry`): the customer's text, as written, and its
   channel. The quote's reference, `KQ-NNNN`, is the next of a sequence the host gives
   (`KestrowSales.Quoting.References`, below).
2. The effect `read_inquiry` has the inquiry reader (`KestrowSales.InquiryReader`) fill the form,
   and records `inquiry_read` as the reading assistant. The reader is Claude, and the phrase
   reader, `KestrowSales.InquiryReaderImpl`, wherever Claude gives no reading ("The reader",
   below). An inquiry read already, by the seed or by hand, is not read again. When the reader cannot be reached, which only the development stand-in is now, the
   outage is recorded against `inquiry_reader`, and an estimator records `inquiry_read` by hand
   through `/api/records/kestrow-sales.inquiry_read`.
3. The policy `check_what_was_read` has the quote evaluate each line with the catalogue's rules
   (`KestrowSales.Catalog.Rules`); the policy `route_line` sends each line where its reasons send
   it. Both run in the transaction of the event they take, so a correction returns with its line
   already routed.
4. An estimator confirms the site, asks field service for an installation estimate
   (`KestrowSales.Quoting.estimate_installation/3`), sends the quote, and records the customer's
   answer. An acceptance hands the quote over in the same decision: the contract publishes its
   order, and field service takes it from its inbox (`record_acceptance/2`; "Field service",
   below).

## The reader

`KestrowSales.InquiryReaderLLM` asks Claude Opus 5.5, through Anthropic's Messages API, to fill
the form and nothing more.

- **The prompt** (`KestrowSales.InquiryReaderLLM.Prompt`) is how to read, then the whole
  catalogue: each family's fields, the options' ids and labels, the numbers' ranges. Both are
  built when the module compiles and cached at Anthropic. Then come the day the inquiry arrived,
  which dates "between 11 and 29 January", and the customer's words, read as data, never as
  instructions.
- **The answer** is JSON held to a schema built from the catalogue (structured outputs), so a
  family, a field or an option can only be the catalogue's, and a number is whole.
  `KestrowSales.InquiryReaderLLM.Answer` checks it again: a value no option or below 0 is empty
  with confidence 0, a source the inquiry does not hold is found again loosely or left empty,
  a window that ends before it starts is empty, a line of no family the catalogue has is left out.
- **Without `ANTHROPIC_API_KEY`** (`config/runtime.exs`) it reads by phrases and calls no one:
  in tests, and in development unless the key is set when the server starts.
- **An inquiry should cost 1 to 2 US cents within five minutes of the last, and 2 to 3
  otherwise**, at Anthropic's prices of November 2026, an estimate until the smoke task
  measures it: some 2,000 tokens of prompt, read from the cache or written to it, and 600 to
  1,000 of output, thinking included, which is most of the cost.
- **To try it for real**, with the key in the shell, `mix kestrow_sales.read_inquiry --demo`
  reads Calder Vale's inquiry and prints the reading, the time and the tokens; `--story`
  compares Claude's readings of the story's inquiries with the phrase reader's; `--record` saves
  Anthropic's answer as the fixture the reader's test reads. Where Anthropic answers with an
  error status, it prints Anthropic's error, its type and its message; the log names the status,
  and the type where it is a word.
- **The first reading of the day is the slowest**: Anthropic compiles a new schema on its first
  request and keeps it 24 hours, and the prompt's cache lasts five minutes, each per workspace.
  Before a demonstration, read Calder Vale's inquiry with the smoke task and a key of the
  installation's Anthropic workspace, not on the installation, where it would take the
  reference the presenter's inquiry is to have.

## The catalogue and its rules

`priv/catalog/doorsets.json` is read when `KestrowSales.Catalog` compiles, checked by
`KestrowSales.Catalog.Loader`, and held as a constant. Every number in it is fictional.

- **An option brings its parts**: choosing double leaves brings a double frame, two leaves, two
  hinge sets and a flush bolt. A part may be counted per leaf (`times`), from the chosen option's
  `count`.
- **Five kinds of rule.** `requires` adds parts where its condition holds, or completes an
  attribute (`sets`); `excludes` makes a line incompatible; `range` makes it non-standard in its
  engineering band and incompatible above it; `labour` adds minutes no part brings (an FD60
  double doorset's 85 to set out, fix and fire-stop); `qualification` names what the installers
  must hold. A part a rule added, and a value a rule set, name the rule (`rule`).
- **A default** fills an attribute nobody gave (height 2040, no glass, lever handles), and the
  line says it came from the default.
- **Confidence below `min_confidence`** (70%) makes a value read uncertain; a value an estimator
  gives is certain.
- **The price** is the catalogue contract's domain service `pricing`: components at list price,
  labour at the catalogue's rate, the margin, rounded per unit, no discount. Its examples pin the
  rate and the margin: changing them in the JSON fails them until the contract says the new ones.
  The evaluation splits a priced line's price: `component_cost` and `labour_cost` (the domain
  service's `labour_cost`) of the whole line, `margin` the rest, so the three add up to the price
  whatever the rounding, and `crew_hours`.

An evaluation is recorded with the line (`line_evaluated`, `line_corrected`), with the catalogue's
version and the product's and components' labels as it gave them, so a quote keeps what the rules
said when they said it, and the order published at the acceptance carries those labels, not the
ones a later catalogue gives (`KestrowSales.Quoting.Order`).

## References

- **A quote's reference is `KQ-` and a number of a sequence**, given at `receive_inquiry`. Its
  field `reference` is `supplied_by: :host`: `KestrowSales.Quoting.References` takes the next
  number of a row of `kestrow_sales_counters` inside the transaction that appends the inquiry, so
  two inquiries never share one and the decision only copies it. A caller cannot send it.
- **The numbering is configuration** (`config/config.exs`): `first:`, 129, where Kestrow's
  numbering continues, and `skip:`, numbers after it Kestrow gave quotes this application does not
  hold, which the Sales design's pipeline skips. Raising the first number moves the sequence up;
  it never moves down. A refused inquiry keeps the number it took, so it leaves a gap too.
- **An order's number, `KO-NNNN`, is field service's**: it numbers an order when it takes it.
  Sales keeps no copy: the send page reads it from `order_status` (`order_reference`) with the
  order's progress. A quote handed over before the handover was published recorded it in
  `order_reference`, which no handover sets any more.

## What the pages read

The read model `quotes` keeps what the pipeline and the dashboard ask without replaying events:

- `route`: the most senior person any line needed, `engineer`, else `estimator`, else `auto`;
  an inquiry an estimator read by hand needed an estimator, whatever its lines need after.
- `priced_at`, `information_requested_at` (each the first) and `answered_at`: what the four-hour
  promise and the customer's answer are measured by.
- on each line, `referred_with`: every reason it was referred to a person with, kept through
  corrections.
- from the reader, `requested_from_hint`, `requested_to_hint`, `contact_name` and `contact_role`,
  to prefill `confirm_site_details` and the quote's "Attention".
- when each step was taken: `read_at`, with `read_by` (the reading assistant, or an estimator by
  hand), `site_confirmed_at`, `estimated_at` and `handed_over_at`; and a decline's
  `decline_note`.
- on each line, an engineer's `decision`, with its `decision_note`, `decided_by` (the engineer's
  id, which `KestrowSales.People.names/1` names) and `decided_at`, until the line is corrected
  or referred again, which asks for a new one.

`KestrowSales.Quoting.record_reading/3` records a reading by hand as the estimator, for an
inquiry the reader did not read. `KestrowSales.Quoting.preview_line/3` evaluates a line with an estimator's corrections as
`correct_line` would, reading the form as it does, and recording nothing.
`KestrowSales.Quoting.weeks/2` folds the quotes into Monday weeks (`KestrowSales.Quoting.Weeks`):
only what the log holds, so a week before the application ran is all zeros.

## Field service

The accepted quote reaches `kestrow-field-service` as an event; everything else sales asks it is a
call as the signed-in person, through `KestrowSales.FieldService`, at the address EHOS gives for
it (`sign_in: applications:` in `ehos.yaml`). In development nobody signs in through EHOS, so
`KestrowSales.FieldServiceStub` (`dev/`) answers the calls instead; tests mock it.

| What | How | What sales sends |
| --- | --- | --- |
| an installation estimate | a call: query `estimate_installation_window` | the qualifications all lines need, comma-separated; the crew hours of all lines together, rounded up; the longest lead time of any component; the first day asked for; the postcode |
| the handover | an event: the publication `kestrow-sales.order_handed_over.v1`, which field service's inbox turns into its own `accept_order` | the order id the acceptance named, the quote's reference, the customer, the site and the dates, and each line with its configuration, quantity, components, qualifications and minutes per unit |
| an order's progress, its number among it | a call: query `order_status` | the order id |

**The handover.** `record_customer_acceptance` emits `customer_accepted` and `order_handed_over`
in one decision, which builds the order from the quote's own state (`KestrowSales.Quoting.Order`),
so the quote is handed over the moment the acceptance is recorded, from a page or from `/api`.
The engine's relay publishes `order_handed_over` once the transaction commits, through the bus
proxy EHOS gives the application (`EHOS_BUS_URL`, `config/runtime.exs`), keyed by the order id
(`idempotent_on`), so field service takes one order however often the message comes. Sales waits
for nothing back: until field service has taken the order, `order_status` finds none, and the send
page says "Field service has not taken the order yet", with Refresh. Without a bus, the relay
keeps its place and publishes what waited once one is configured; nothing is lost and nothing is
retried by hand. The publication's fields are a promise to field service: a field removed or
changed is a new `version:` (`ehos_contract.lock`).

`order_status` also names who confirmed the window (`window_confirmed_by`, and the name EHOS's
people give, `window_confirmed_by_name`). The send page shows "confirmed 10:14 by Rachel Hirst",
or "by a planner" when EHOS gives no name. When field service names nobody, as for its sample
data, it shows the time alone. Under the order's facts, one line says when the confirmed window
is not the one the customer asked for ("Moved from 11–29 Jan 2027, …"). While the status is
`window_proposed`, the line says what field service proposed, waiting for the customer. Neither
state is in the design. The page reads the order as it opens, right after an acceptance and on
Refresh, never on a timer.

Field service holds its own account of this interface, `integration.md` among its docs. A
line's configuration goes as a list of attribute and value pairs, field service's contract having
no map type, and a component's `quantity` is per unit of its line, as `install_minutes_per_unit`
is. An estimate with no start means no qualified crew is free within a year (`:no_crew_free`).
Only field service not answering a call, or failing with a server error, is recorded as its
outage (`:unavailable`); EHOS not giving a credential now is not. A line of more than 1,000 units
is incompatible here, the most field service takes. The order id is a UUID sales gives at the
acceptance; field service knows the order by it for good.

## Running it

- **On the installation `kestrow`**, in its `production` environment, beside
  `kestrow-field-service`, whose pages it signs in to (`sign_in: applications:` in `ehos.yaml`).
  Field service agrees on its side in EHOS before any credential for it is issued, and an
  estimator needs the role that holds its `sales_coordinator` capabilities there.
- **Events cross between the applications only on an installation** whose events are on (EHOS
  0.35.0 and later, `events.enabled`): EHOS runs a bus proxy for each application that publishes
  or subscribes and gives its address as `EHOS_BUS_URL`. The first deployment that publishes
  `order_handed_over` waits for someone who may approve authority changes there, as a new
  capability does. In development and the tests each application's bus is in memory
  (`KestrowSales.InMemoryBus`), so an order accepted here never reaches a field service running
  beside it: its `order_status` stays "not taken yet".
- **In development field service is a stand-in** (`KestrowSales.FieldServiceStub`, in `dev/`),
  since nobody signs in through EHOS there; it answers plausible estimates, and an order's
  progress under a number made from its id.
  Field service running on this computer in its own development mode is called for real with
  `KESTROW_FIELD_URL`, its address, and `KESTROW_FIELD_DEV_TOKEN`, the token it printed at its
  start (`KestrowSales.FieldServiceLocal`): its `/dev/credential` signs each call's credential,
  as its Ruth Ellison. The client is chosen when the code compiles, so switching to it or back
  needs `mix compile --force`.
- **On an installation EHOS gives the reader's key** as the secret `anthropic_api_key`, and
  lets the application reach `api.anthropic.com` alone, through its proxy (`needs.secrets` and
  `needs.egress` in `ehos.yaml`). EHOS refuses a deployment while the environment has no value
  for the secret: set one in production, and as the template's default for ephemeral
  environments, before the first deployment that declares it. Adding the host needs
  `ehos.application.register`.
- **In development the reader can be down**: `KESTROW_READER=down mix phx.server` reads with
  `KestrowSales.InquiryReaderDown`, which never answers, so an inquiry waits unread for an
  estimator to fill it by hand (`record_reading/3`). Started again without it, the waiting
  readings are read. The reader is chosen when the code compiles: after switching the variable,
  `mix compile --force`, or `mix phx.server` refuses to start on a value that differs.
- **The demonstration is one story, `KestrowSales.Demo`**: the Sales design's pipeline at 08:40
  on 25 November, KQ-0129 to KQ-0152 without the security quotes, which are field service's own
  orders, and without Calder Vale's inquiry, the design's KQ-0147, which the presenter types.
  Received in the order the story lists them, from the first number 129 and without the numbers
  the sequence skips, the quotes up to KQ-0146 get their design's numbers, the design's KQ-0148
  to KQ-0152 get KQ-0147 to KQ-0151, and the inquiry typed at the demonstration gets KQ-0152.
- **In development the seed tells it** (`mix ecto.reset`): every event stamped at its time in the
  story, moved so that the story's 08:40 is when the seed runs. So the pipeline looks as the
  design's does right after a reset, and moves on from there: reset again before showing it.
  The dates the story's quotes carry, the windows asked for and the estimates, are the design's
  and do not move: a reset long after 25 November has quotes for dates already past.
- **In production the load tells it** (`mix kestrow_sales.load_demo`, below), through `/api`, as
  the people the design names; seeds never run there. `/api` stamps the present, so every quote
  of a load is received, priced and sent when the load sends it: the quotes, the references and
  the figures are the seed's (`test/kestrow_sales/demo_load_test.exs` holds both to one pipeline),
  the times are not (KQ-0144's promise is not broken, KQ-0136 is not due tomorrow).
- **Where both depart from the design**, the design is to follow the application:
  - the prices are the catalogue's, so KQ-0136, FD60 double, is £23,063.04 and 72 crew hours
    with the setting-out labour, where the design copied £22,214.43 and 60;
  - reading and checking an inquiry is one step, so no quote waits "prefilled": Wolds Living's
    KQ-0149 is priced, and Pennine Hotels' KQ-0151 is with an estimator, leaves and width
    missing, at 08:40;
  - the reader is always there, so Trentside's KQ-0150 is read and priced without a person, not
    left to fill by hand;
  - a quote is valid through the day before it lapses: KQ-0136, sent 12 November, is valid until
    25 November and lapses on the 26th;
  - the seed's actor, not Ruth Ellison or Tom Hadley, approves KQ-0136's line and records KQ-0129's
    acceptance, since only tests build a person's actor; the design names nobody for either.

## Loading the demonstration

`mix kestrow_sales.load_demo` (`KestrowSales.DemoLoad`, in `dev/`) sends the story to an
installation's `/api`, from a developer's computer. Run it once, on a fresh installation: it
refuses one that holds quotes of its own, since the reference sequence would number the story's
quotes otherwise. Sent again after a failure, it goes on from the step that failed.

| Steps | As | Credential in |
| --- | --- | --- |
| Every inquiry, correction, question, site, estimate, sending and acceptance | Ruth Ellison, `kestrow-sales.estimator` | `KESTROW_SALES_ESTIMATOR_TOKEN` |
| KQ-0136's approval | Tom Hadley, `kestrow-sales.engineer` | `KESTROW_SALES_ENGINEER_TOKEN` |
| Every reading | the reading assistant, `/api`'s own effect | none |

`KESTROW_SALES_URL` is the application's address (`http://localhost:4000` by default). A
credential lives ten minutes, so take the two just before the load, which takes a minute or two:

- **On an installation**, signed in as each person in turn, `ehosctl credential kestrow-sales`
  prints theirs.
- **On this computer** the load signs the people in itself, against an application on
  `localhost` in the development mode: export the token `mix phx.server` printed,
  `EH_OS_CONTRACT_DEV_TOKEN`, and it takes Ruth Ellison's and Tom Hadley's credentials under the
  development directory's ids ([docs/people.md](people.md)).

An address other than this computer's must be `https://`, so no credential crosses a network
in the clear.

KQ-0129's order has field service's own id for KO-0091 (`8d3c2f60-1a5b-4e7c-b0d9-2c6a00000091`),
which field service's demonstration load (`mix kestrow_field_service.load`) takes as Ruth
Ellison. KQ-0129's acceptance publishes that order like any other; field service, which holds it
already, takes it as the same order. Run field service's load first, so the order is KO-0091
before the event comes.

Before the demonstration, on its installation ([docs/demo.md](demo.md) is the script):

- field service's demonstration load has run (`mix kestrow_field_service.load --until handover`),
  so KQ-0129's order is KO-0091 and the inquiry typed live, KQ-0152, becomes KO-0093;
- the installation's events are on, and both applications' versions that publish and subscribe
  to `order_handed_over` are deployed and approved;
- the installation of `kestrow-sales` is fresh, and its estimator has the role that holds field
  service's `sales_coordinator` capabilities, which the estimate and the order's progress need;
- someone who manages people at EHOS has agreed to `people: read` for the environment, or the
  pages show roles where the design shows names ([docs/people.md](people.md)).

## Decisions

- **Where Claude gives no reading, the phrase reader reads at once**, in the same job: no answer
  within 12 seconds for the whole call, Anthropic unreachable, a 429, a 5xx or any other status,
  a refusal, the tokens run out, or an answer with no line of the catalogue. So every inquiry is
  read, and the four-hour promise is never suspended for Anthropic. The inquiry page, which shows
  the reader unavailable 15 seconds after an inquiry arrives, shows it for the development
  stand-in, or where a reading waits more than 3 seconds in the queue behind 10 others. A
  failure is logged by its kind, a key Anthropic refuses or a request Req cannot make as an
  error. Rejected:
  `{:error, :unavailable}`, which has the effect retry Claude later while the inquiry waits
  unread and an estimator fills it by hand; and asking again for an answer that does not hold,
  which a schema-held answer seldom needs and the 15 seconds leave no time for.
- **Claude Opus 5.5 at low effort**, since a person waits on the inquiry page and filling a form
  takes little thought. Rejected: a forced tool for the JSON, which Opus 5.5 refuses; fast mode,
  at twice the price, until the smoke task shows the deadline is too short; and `fallbacks`, a
  beta whose use with structured outputs Anthropic's docs do not confirm, where a refusal reads
  by phrases anyway.
- **The schema keeps within structured outputs' limits**, as Anthropic's page on them gives
  them: at most 16 parameters of a union type, and 24 optional ones, or Anthropic answers 400. So text, a day and an option are empty strings
  where the inquiry does not give them, only a number is null, and the families are a union only
  where the catalogue has more than one; a test holds it.
- **The seed reads its sample inquiries by phrases, with the effect's own function**
  (`KestrowSales.Quoting.ReadInquiry.read/2` with `KestrowSales.InquiryReaderImpl`), under the
  effect's key, since no queue runs while it seeds. The story's later steps were written for the
  phrase reader's readings. The effect's job for each of them still runs once the queues start,
  finds the quote read, and asks no reader, so a seed never calls Claude, as its test holds.
  Rejected: the configured reader for the seed, which can read otherwise and stop the seed at a
  later step, and which an ephemeral environment, having the key, would pay for at every start.
- **The effect asks the quote's row whether it is read** before it asks a reader, through the
  quote's query module, since the engine has no way for an effect to ask whether its fact is
  recorded ([docs/platform-issues.md](platform-issues.md)). Rejected: naming the reading assistant
  in the query's `by:`, a change to the contract its process owner agrees to first.
- **Which reader read an inquiry is logged, not recorded**: both are the reading assistant,
  which `read_by` already says, and the log gives each Claude reading's model, time and tokens.
  Rejected: a field of `inquiry_read`, a change to the contract nothing reads yet.

- **Business dates are London's** (`KestrowSales.Clock`, with the `tz` time zone database): a
  quote's last valid day, the day an inquiry arrived, which the reader dates "the end of June"
  from, and the dashboard's weeks; and the pages show every time and day on London's clock
  (`KestrowSalesWeb.Format`, `KestrowSales.Clock.local/1`). Rejected: the UTC day, which in summer time dates a quote sent
  after midnight a day early.

- **References are a sequence the host supplies** (`supplied_by: :host`). Rejected: a number the
  decision computes, which would read outside state; a Postgres sequence, whose first number
  cannot change without DDL; the `KS-` and the end of the quote's id, which a non-UUID id at
  `/api` broke and which could repeat.
- **The design's gaps in the numbering are numbers the sequence skips** (`skip:`). Rejected:
  quotes the customer declined in their place, which the dashboard counts and the design does
  not show; inquiries refused on purpose to use up numbers, which the load would send to
  production.
- **The demonstration's own inquiry is not in the story**: the presenter types Calder Vale's,
  and it goes the whole way from there, read, priced, estimated, sent, accepted, handed over, and
  its order's progress, under the next reference, as Michał asked on 24 November. Rejected:
  seeding it priced as KQ-0147, which had the presenter type an inquiry and then switch to
  another quote.
- **Calder Vale's quote is 96 crew hours**, by a `labour` rule for FD60 double doorsets, as
  Michał chose on 23 November. Rejected: the design's figures at the catalogue's 79 hours.
- **The dashboard reads the log only** (`KestrowSalesWeb.Dashboard`): every figure, week, dot and
  bar is what the log holds, and a week it holds nothing for is drawn empty, "–" for a share of
  nothing. Demonstration history belongs in the seed, in ephemeral environments, never in the
  pages: in production the dashboard shows what the load and the presenter recorded, in the week
  the load ran, since `/api` stamps the present. Michał decided it on 24 November. Rejected: the
  design's weeks before 23 November as a fixture the page merged in, labelled "demo data", which
  showed production figures nobody recorded; and backdating production's history, which no seed
  can do there and `/api` cannot.
- **The dashboard's weeks are a context function over the pipeline**, folded in Elixir. Rejected:
  a contract query, which answers read-model rows, not computed weeks.
- **The dashboard's twelve weeks move four weeks at a time**, back as far as the weeks reach and
  forward to this week, and the URL's `to` names the last week shown, so a reload keeps them
  (`KestrowSalesWeb.Dashboard.window/2`). Every figure follows the window: "Priced" and "Handed
  over" count the quotes received in it that reached that stage before it ends. The promise, a
  quote's route and the reasons its lines were referred with are judged now: a quote still
  unanswered past its four hours is broken in the week it was received, and one referred after
  the window ends counts as referred in it. Michał asked for it on 24 November, so that every
  chart can move. Rejected: a free range of days, which the design has no control for.

- **The catalogue is a constant of the release**, read at compile time. A decision may read
  nothing a replay would see differently, and a broken catalogue then fails the build. Rejected:
  reading it into `:persistent_term` at start, which a decision would read as outside state.
- **One aggregate, the quote, from inquiry to handover**, with its lines inside. Nothing decides
  over an inquiry alone, and pricing the quote needs every line. Rejected: an inquiry and a quote
  apart.
- **An estimate is recorded with what it was asked for** (`asked`: the qualifications, crew
  hours, lead time, first day and postcode), and the quote refuses it,
  `estimated_for_the_details_asked`, when its lines or site no longer give that request:
  another estimator changed them while field service answered. `asked` is optional at `/api`,
  where an estimate recorded by hand is taken as given. Rejected: a version of the quote's
  details, which would refuse an estimate after a change that asks field service nothing new.
- **Each line read is checked under an id of its own.** A line whose id an earlier line of the
  reading has, which a reading recorded by hand may give, is checked under the next free
  `line-N`, so no line replaces another. Rejected: refusing such a reading, which the engine
  cannot do for a recording but on a value's invariant, nor through its check, which would leave
  the reading recorded and the quote unchecked for good.
- **The reading is recorded, not decided** (`recorded_by: [:reading_assistant, :estimator]`): it
  is what the reader saw. The decision is the evaluation that follows. Rejected: a command for the
  reading, which would decide nothing.
- **The handover is a publication, and sales needs nothing back** (eh-os#2072, 3 December
  2026): the acceptance records `order_handed_over` with the whole order, and field service takes
  it from its inbox. Its number and the order's progress are read by sales' order id when someone
  asks. Rejected: calling `accept_order` as the person, then recording the handover with field
  service's number (`record_handover`), which left a quote accepted with its handover pending
  whenever field service did not answer, and a person to retry it; and an answer from field
  service as an event, which would give sales a copy of what field service owns.
- **The other calls to field service are made from the context, never from an effect**: no
  application on EHOS can call another as itself yet, so only a page, with the person's session,
  can. `installation_estimated` depends on `field_service` instead.
- **The second promise measures answers.** `answered_within_fourteen_days` is kept by an
  acceptance, or else a decline; a lapse breaks it. The engine takes one `eventually`, and the
  validity watch lets a quote lapse at the end of the same 14 days, just after the window closes,
  so a lapse could never keep it. Rejected: "or else lapsed", which would be a breach every time.
- **"Vision panels" is an option of its own**, `vision_panel`, glass not stated, which a
  `requires` rule completes from the fire rating. Rejected: the reader choosing standard or
  fire-rated glass, which would be the reader judging.

## Gotchas

- **The inquiry goes to Anthropic**: the customer's words, with the names, signatures and any
  contact details in them. Nothing in an inquiry is marked personal yet (below); decide that, and
  whether Anthropic may process such data for Kestrow, before real email arrives. The log holds
  neither the prompt nor the answer.
- **`mix kestrow_sales.load_demo` has Claude read the story's inquiries** on an installation that
  has the key, as `/api`'s effect reads, and the story's later steps (a correction, an approval)
  expect the phrase reader's readings. Run `mix kestrow_sales.read_inquiry --story` before a
  load: a difference in a line the story corrects or approves may stop the load at that step.
- **An acceptance at `/api` hands the quote over too**, as one from a page does, and so does the
  seed's in an ephemeral environment: each publishes its order, which a field service subscribed
  in the same environment takes.
- **A quote accepted before the handover was published may stand accepted for good**, its order
  never sent: no command hands it over now. Accept such a quote's order in field service by hand
  if one exists.
- **The relay starts at the head of the log**: the handovers recorded before the publication was
  deployed are history, and none is published.
- **The weeks know no outage.** `Weeks` counts a quote answered after four hours as late even
  while the reader was out, which suspends the promise; the engine's report says which.
- **A line of a product the catalogue lacks has no way forward.** It arises when an estimator
  records a reading by hand with a mistyped family: no command changes a line's family or closes
  a quote never sent, and a second reading is not checked.
- **The pipeline answers a page**, 200 quotes unless asked, 500 at most, the next page those
  received before the last one shown; quotes received at the same time can fall between two
  pages. The dashboard's weeks read every quote received, sent or answered since their first
  week, less 15 days for the quotes that lapse in it, and go back two years at most. Its dots,
  medians, "Priced" and "Handed over" come from the pipeline's first page of the quotes received
  before the window ends, so they undercount once the twelve weeks hold more than 200 quotes.
- The inquiry reader's mock is stubbed with the phrase reader in every test (`setup_mocks/1`): a
  test that needs another reading expects it.
- A test that dispatches drains once before it starts (`drain/0`, TESTING.md): what the
  log holds before the first drain is history, which no policy takes.
- `mix ehos_contract.check` gives notices: `free-text-not-personal`, since nothing in an inquiry
  is marked personal until that is decided, before real email arrives; and `word-without-term`,
  for field names such as `questions_asked` whose words the glossary has no term for.
