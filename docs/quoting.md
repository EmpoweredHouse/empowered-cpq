# Quoting

How an inquiry becomes a priced quote and an order: the reading, the catalogue's rules, who sees
which line, and what sales asks of field service. The contract
(`lib/kestrow_sales/contracts/quoting.ex`) and the process module
(`lib/kestrow_sales/processes/inquiry_to_order.ex`) are the specification; this page holds what
they cannot say.

## The flow

1. An estimator receives an inquiry (`receive_inquiry`): the customer's text, as written, and its
   channel.
2. The effect `read_inquiry` has the inquiry reader (`KestrowSales.InquiryReader`) fill the form,
   and records `inquiry_read` as the reading assistant. When the reader cannot be reached, the
   outage is recorded against `inquiry_reader`, and an estimator records `inquiry_read` by hand
   through `/api/records/kestrow-sales.inquiry_read`.
3. The policy `check_what_was_read` has the quote evaluate each line with the catalogue's rules
   (`KestrowSales.Catalog.Rules`); the policy `route_line` sends each line where its reasons send
   it. Both run in the transaction of the event they take, so a correction returns with its line
   already routed.
4. An estimator confirms the site, asks field service for an installation estimate
   (`KestrowSales.Quoting.estimate_installation/3`), sends the quote, and records the customer's
   answer. An acceptance hands the quote over (`record_acceptance/3`).

## The catalogue and its rules

`priv/catalog/doorsets.json` is read when `KestrowSales.Catalog` compiles, checked by
`KestrowSales.Catalog.Loader`, and held as a constant. Every number in it is fictional.

- **An option brings its parts**: choosing double leaves brings a double frame, two leaves, two
  hinge sets and a flush bolt. A part may be counted per leaf (`times`), from the chosen option's
  `count`.
- **Four kinds of rule.** `requires` adds parts where its condition holds, or completes an
  attribute (`sets`); `excludes` makes a line incompatible; `range` makes it non-standard in its
  engineering band and incompatible above it; `qualification` names what the installers must
  hold.
- **A default** fills an attribute nobody gave (height 2040, no glass, lever handles), and the
  line says it came from the default.
- **Confidence below `min_confidence`** (70%) makes a value read uncertain; a value an estimator
  gives is certain.
- **The price** is the catalogue contract's domain service `pricing`: components at list price,
  labour at the catalogue's rate, the margin, rounded per unit, no discount. Its examples pin the
  rate and the margin: changing them in the JSON fails them until the contract says the new ones.

An evaluation is recorded with the line (`line_evaluated`, `line_corrected`), with the catalogue's
version, so a quote keeps what the rules said when they said it.

## Field service

Sales calls `kestrow-field-service` as the signed-in person, through `KestrowSales.FieldService`,
at the address EHOS gives for it (`sign_in: applications:` in `ehos.yaml`). In development nobody
signs in through EHOS, so `KestrowSales.FieldServiceStub` (`dev/`) answers instead; tests mock it.

| Call | Field service's capability | What sales sends |
| --- | --- | --- |
| an installation estimate | query `estimate_installation_window` | the qualifications all lines need, comma-separated; the crew hours of all lines together, rounded up; the longest lead time of any component; the first day asked for; the postcode |
| a handover | command `accept_order` | the order id the acceptance named, the quote's reference, the customer, the site and the dates, and each line with its configuration, quantity, components, qualifications and minutes per unit |
| an order's progress | query `order_status` | the order id |

Field service holds its own account of this interface, `integration.md` among its docs. A
line's configuration goes as a list of attribute and value pairs, field service's contract having
no map type, and a component's `quantity` is per unit of its line, as `install_minutes_per_unit`
is. An estimate with no start means no qualified crew is free within a year (`:no_crew_free`).
Only field service not answering, or failing with a server error, is recorded as its outage
(`:unavailable`); EHOS not giving a credential now is not. A line of more than 1,000 units is
incompatible here, the most field service takes.
The order id is a UUID sales gives at the acceptance; field service takes the same order under it
once, so a handover that failed is tried again with it (`hand_over/3`) while the quote stays
accepted, its handover pending. Another order under an id it took is refused,
`accepted_order_unchanged`.

## Running it

- **On the installation `kestrow`**, in its `production` environment, beside
  `kestrow-field-service`, whose pages it signs in to (`sign_in: applications:` in `ehos.yaml`).
  Field service agrees on its side in EHOS before any credential for it is issued, and an
  estimator needs the role that holds its `sales_coordinator` capabilities there.
- **In development field service is a stand-in** (`KestrowSales.FieldServiceStub`, in `dev/`),
  since nobody signs in through EHOS there; it answers plausible estimates and takes every order.
- **Seeds never run in production**, so the demonstration's data is entered there through the
  commands, as an estimator: the inquiries of `KestrowSales.Seed`'s `small` profile.

## Decisions

- **The catalogue is a constant of the release**, read at compile time. A decision may read
  nothing a replay would see differently, and a broken catalogue then fails the build. Rejected:
  reading it into `:persistent_term` at start, which a decision would read as outside state.
- **One aggregate, the quote, from inquiry to handover**, with its lines inside. Nothing decides
  over an inquiry alone, and pricing the quote needs every line. Rejected: an inquiry and a quote
  apart.
- **The reading is recorded, not decided** (`recorded_by: [:reading_assistant, :estimator]`): it
  is what the reader saw. The decision is the evaluation that follows. Rejected: a command for the
  reading, which would decide nothing.
- **Field service is called from the context, never from an effect**: no application on EHOS can
  call another as itself yet, so only a page, with the person's session, can. `installation_estimated`
  and `order_handed_over` depend on `field_service` instead.
- **The second promise measures answers.** `answered_within_fourteen_days` is kept by an
  acceptance, or else a decline; a lapse breaks it. The engine takes one `eventually`, and the
  validity watch lets a quote lapse at the end of the same 14 days, just after the window closes,
  so a lapse could never keep it. Rejected: "or else lapsed", which would be a breach every time.
- **"Vision panels" is an option of its own**, `vision_panel`, glass not stated, which a
  `requires` rule completes from the fire rating. Rejected: the reader choosing standard or
  fire-rated glass, which would be the reader judging.
- **The seed reads its sample inquiries with the effect's own function**
  (`KestrowSales.Quoting.ReadInquiry.read/1`), under the effect's key, since no queue runs while
  it seeds; the effect's later run records nothing more.

## Gotchas

- **A handover can be recorded without field service.** Every command is served at `/api` too,
  and `record_handover` is an estimator's, so a call there records it with no order sent. Only
  `KestrowSales.Quoting.hand_over/3` sends the order first. Narrowing its `by:` to the
  application's own actor needs the process owner's agreement.
- **A line of a product the catalogue lacks has no way forward.** It arises when an estimator
  records a reading by hand with a mistyped family: no command changes a line's family or closes
  a quote never sent, and a second reading is not checked.
- **Two estimators at once** can record an installation estimate for the lines one of them read
  before the other corrected them: the estimate is not tied to the lines it was asked for.
- **The pipeline answers every quote of a status**, with its text and lines: enough for the
  demonstration, not for years of quotes.
- The inquiry reader's mock is stubbed with the phrase reader in every test (`setup_mocks/1`): a
  test that needs another reading expects it.
- A test that dispatches drains once before it starts (`EhOsContract.Testing.drain/0`): what the
  log holds before the first drain is history, which no policy takes.
- `mix eh_os_contract.check` gives notices: `free-text-not-personal`, since nothing in an inquiry
  is marked personal until that is decided, before real email arrives; and `word-without-term`,
  for field names such as `questions_asked` whose words the glossary has no term for.
