<!-- ehos_app:web -->
# The web layer

`lib/kestrow_sales_web/` is how people and other applications reach this one: the router, the
controllers, the components and layouts, and the health plug EHOS probes.

This section is the installer's (`ehos_app`), between its two markers: an upgrade of the template
rewrites it. Write this application's own rules below it.

- **A LiveView or a controller orchestrates**: params in, one context call, render. It neither
  composes domain calls nor reshapes domain data for its template; each of those is a context
  function, or a function component's job. Its test runs the real context, or mocks the function
  it calls, and goes through the real sign-in.
- **What goes over the wire is shaped by the `*JSON` or `*HTML` module**: a JSON answer's field
  names, a date as ISO 8601, a URL. The controller hands `render/3` what the context answered, as
  it is.
- **A command reaches a contract through one of two doors**, each with a credential EHOS issued.
  Another application or an agent sends it to `/api`, to `EhosContract.Plug`, in a router pipeline
  that starts with `EhosContract.Auth.Plug`; never route to a command around it. A page issues it
  as the person signed in: it calls a context function with the actor and the params, which calls
  `EhosContract.call/3`, and the engine asks its `Authorizer` first, as the plug does
  (`deps/ehos_contract/packages/ehos_contract/docs/calls.md`, "Call the contract from other code"). `call/3` is the one
  way in for what a person sends, as for what `/api` receives: it asks whether they may before it
  says what is wrong with the params, refuses a field the host supplies, and checks the rest as
  the plug does. So what a person sends through a page, a controller or `/api` (a form, an upload,
  an import they start there) never goes to `EhosContract.dispatch/3`, from a page, a controller
  or a context, nor as a `:system` actor, which no `Authorizer` is asked about, but for one kind
  of job below. `dispatch/3` is for code that runs with no request through those doors: a scheduled
  job, the sample-data seed, a task run from a shell or a release. The seed acts as the domain's
  seed actor `:sample_data`, or, in a project whose seed `/ehos-app:sample-data` has not moved
  yet, as a `:system` actor of that name. No code in `lib/` but the seed acts as `:sample_data`:
  the seed actor may issue each person's command that the domain does not leave out, in every
  scope, with no `Authorizer`, and the guard against production is in the seed alone. The one
  exception is a background job a person starts there, such as an upload an Oban job processes after
  their credential has expired. The request that starts it goes through `call/3` like any other: it
  sends a command as the person, such as one that records the upload, and enqueues the job only once
  that command is accepted, so the `Authorizer` and the person's scopes are asked first. A request
  sent again is accepted as a duplicate, and the job does its work once. The job is unique in Oban
  by the person's subject and the command's idempotency key (`unique: [period: :infinity, keys:
  [:subject, :idempotency_key]]`, both in its args, with Oban's default `states:`): a duplicate
  enqueues nothing more while a job with those keys is waiting, running, retrying or completed, and
  one sent again after an enqueue was lost still enqueues it. A job that runs again, retried, or
  enqueued again once Oban pruned, discarded or cancelled its row, skips the work already done and
  does the rest, which it does not learn from Oban: each `:system` command it sends carries its own
  idempotency key, made from the person's subject, the request's key, the command's name and, for a
  command sent once per item, the item's id, and hashed when it would pass the engine's 255 bytes,
  so a second run gets a duplicate receipt; other work writes its mark in the transaction of that
  work, and a call to an outside system passes the key to a system that honours it, or else first
  claims the call with a unique mark in its own transaction, so two runs that overlap cannot both
  make it. The job then either does only the work around the commands the request sent, or runs as a
  `:system` actor that the domain declares and the command's `by:` names for that job, agreed with
  the process owner. Such a job acts only on what the accepted command holds, and records the person
  by the subject of the actor `call/3` was given, never by one from the params. It never rebuilds
  the person's actor with `EhosContract.Actor.credential/3`: the `Authorizer` would be asked about
  capabilities from the past, or forged ones, so a capability revoked since still works. In the
  application, only tests call that function; `ehos_contract_auth` builds the actor from a
  credential it verified. A page sends its form's params as the form sent them, through a context
  that calls `call/3` with `form: true`, and with `data:` holding what the page decided, such as the
  identity of the unit the form is for: the engine reads each field as `EhosContract.Form` does
  (text at every level, a blank as absent, the rows of `inputs_for`), so no page or context converts
  a form's text by hand, builds the command's struct (`Form.to_struct/1`, `struct/2`) or calls
  `dispatch/3` (`deps/ehos_contract/packages/ehos_contract/docs/forms.md`). The page may build its changeset with
  `EhosContract.Form.changeset`, by the capability's name the context sends and with the same
  `data:`, to show the person what is wrong as they type, and puts the context's refusal on it with
  `EhosContract.Form.refused/3`, which leaves out an error the changeset already holds. The context
  is handed the params, never a struct. A LiveView asks `EhosContract.Auth.Session.actor/2` for the
  actor again on each event that issues a command, since a credential lives ten minutes. A form's
  idempotency key is fresh for each form, and new again once a submit is accepted: the engine
  answers a second call with an accepted command's key as a duplicate of it, whatever its
  params.
- **A page that needs a person** sits behind the `:signed_in` pipeline, and reads them with
  `EhosContract.Auth.Session.actor/1`. People sign in through EHOS at `/auth/ehos`, never through
  a login of this application's own. Keep EHOS's tokens out of assigns and pages: a credential for
  another application (`Session.credential/3`) is sent from the server.
  `AccessController`, which the template routed at `/access`, is such a page.
- **The way in and out is at the top of the root layout**, `components/layouts/root.html.heex`:
  `SignInComponents.sign_in_or_out/1`, which reads the session from `@conn`. Every page renders
  the root layout, a LiveView's included, so replacing the home page keeps it. Keep it there, or
  in another template that has a conn: a LiveView's own layout has none.
- **The health plug** serves `/health/live` and `/health/ready` on the health port `ehos.yaml`
  declares. EHOS probes it there, and never exposes that port.
- **Phoenix's rules** for the version this project was generated with are in
  [docs/phoenix.md](../../docs/phoenix.md). Read them before changing a template, a component, a
  LiveView or a route.
- **The UI follows the EmpoweredHouse design system** by default, from the `ehos_design`
  dependency: `assets/css/app.css` imports it, and the endpoint serves its fonts. Build on
  `core_components.ex`, which it styles, and on its utilities (`bg-surface-1`,
  `text-fg-secondary`, `border-line-faint`) rather than Tailwind's own colours. Override a token
  at the end of `app.css`; `deps/ehos_design/packages/ehos_design/README.md` says how to replace the look.

<!-- /ehos_app:web -->

## This application's web layer

- **The pages are the Sales design's screens** ("Kestrow Sales — UI design", a Claude Design
  canvas): its stylesheet is `assets/css/kestrow.css`, unlayered over `ehos_design`, so where the
  two differ the design wins; it adds `--accent-mark` and `--series-person` in the four places the
  package's README names. `Layouts.shell/1` is every page's frame, and a page keeps the canvas's
  markup and inline styles, so the two can be compared line by line.
- **Pages call `KestrowSales.Quoting`**, which reaches field service as the person signed in. A
  page's pure shaping of what the context answers lives beside it (`Pipeline`, `QuoteView`,
  `InquiryView`, `Dashboard`); `KestrowSalesWeb.SignedIn` gives each page the actor, the person
  (named by `KestrowSales.People`) and the session field service is called with.
- **Nothing pushes a change to a page**: a page that waits on the contract reads again on a timer
  (the pipeline every two seconds, an inquiry being read every 400 ms), every page's `now` moves
  on at each minute (`SignedIn`), and a call to field service runs in the background and shows
  its progress bar for one pass at least (reading an order again, 900 ms, as the design's
  refresh; the read as the send page opens, none).
- **A reveal is timed in CSS**: LiveView renders the inquiry's reading at once, so each value,
  rule and step of the status line carries its `animation-delay`, at the design's times
  (`InquiryLive`), and what waits for it (a dashed placeholder, "Waits for the reading.") leaves
  at that time (`k-until`, `k-between`, `k-stack` in `kestrow.css`). Under reduced motion these
  are hidden and everything shows at once. On coming back to the pipeline, a card that reached
  its stage in the last ten seconds is washed (`Pipeline.moved_lately/3`), as one seen moving is.
- **The way out is in the person's menu** of the top bar, since the design's top bar takes the
  place of the root layout's bar on these pages (`assigns[:shell]` hides it there). This narrows
  "The way in and out is at the top of the root layout" above: pages outside the shell keep it.
- **The dashboard shows what the log holds, and nothing else**: no fixture, no design figure
  presented as data ([docs/quoting.md](../../docs/quoting.md), "Decisions").
- **Every role signs in locally at `/dev/sign-in`** with the token the server prints at its start:
  Ruth Ellison and Tom Hadley under the ids `docs/people.md` names, with the actor
  `kestrow-sales.estimator` or `kestrow-sales.engineer`.
- `/api` serves every command and query of `KestrowSales.Contracts.Quoting`; an acceptance
  there hands the quote over as one from a page does ([docs/quoting.md](../../docs/quoting.md),
  "Gotchas").
