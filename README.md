# Empowered CPQ

**Turn a customer’s email into a configured, priced quote.**

Empowered CPQ helps sales teams see which inquiries they can price immediately, which need
a question answered and which need an engineer’s approval. It runs on
[EmpoweredHouse OS](https://github.com/EmpoweredHouse/eh-os) (EHOS).

[Product tour](#from-inquiry-to-order) · [Try it locally](#try-it-locally) · [Quick start](#quick-start) · [Adapt the demo](#adapt-the-demo)

![Sales pipeline with quotes grouped by stage and labelled Auto, Estimator or Engineer](docs/screenshots/pipeline.png)

## From inquiry to order

A contractor asks an example manufacturer for 12 double-leaf fire doors. The email mentions
vision panels and panic bars. How does the estimator know to include seals, closers
and the extra time needed to fit the doors?

### What goes into the price?

The inquiry reader extracts the dimensions, fire rating and hardware from the email.
The manufacturer’s catalogue applies the rules its estimators and engineers use.
Each fire-rated leaf needs seals and a certified closer. Each double-leaf FD60 doorset
needs an extra 85 minutes for setting out and fire-stopping.

![The customer’s email, the specifications read from it and the rules that priced 12 doorsets](docs/screenshots/inquiry.png)

Each of the 12 doorsets has two leaves. Open the quote to see the **24 seal sets and 24 closers**
added by those rules. The estimator can check the parts, labour and margin before sending
the quote. The installation window is still an estimate.

![Quote showing the two highlighted components, 96 crew hours and an estimated installation window](docs/screenshots/quote.png)

### Who takes it from here?

When the customer accepts, CPQ publishes the order for
[Field Service Management](https://github.com/EmpoweredHouse/empowered-field-service-management).
The estimator can see that the order was received while the planner still needs to confirm
the dates and book a crew.

![The same quote after acceptance, with the simulated order received and the crew still to be booked](docs/screenshots/handoff.png)

These screenshots show the running local app with sample data. Locally, **Send quote**
records the action without emailing anyone. A stand-in supplies installation estimates and
order status. The [presenter guide](docs/demo.md) covers the live handoff between two apps
on a connected EHOS installation.

## Try it locally

1. Follow the [quick start](#quick-start). You can leave `ANTHROPIC_API_KEY` unset.
   The built-in phrase reader handles this example.
2. Open the development sign-in link printed by the server. Under **Actors**, select the
   role ending in `.estimator` and choose **Sign in**.
3. Choose **New inquiry**, select **Email** and enter **Calder Vale Construction Ltd** in **From**.
   Paste the email below and select **Read inquiry**.

~~~text
Hi sales team,

We're the main contractor on the Kirkgate Student Residence, Leeds LS2. Could you quote for 12 FD60 double-leaf doorsets, 1800 x 2100, with fire-rated vision panels and panic bars on all of them?

We'd need them installed between 11 and 29 January 2027.

Thanks,
Joanne Pryce
Package Manager, Calder Vale Construction Ltd
~~~

Look for **Priced without a person** and **£30,750.72**. Select **Open quote**.
Set **Site** to `Kirkgate Student Residence, Leeds` and **Postcode** to `LS2` so the postcode
appears only once. Choose **Confirm site and dates**, then **Check installation window**.
Select **Send quote** on both screens, then **Record acceptance**. The quote should now
show **Handed over**. The dates come from the sample email and stay fixed when you
reload the demo data.

### When does someone need to step in?

Open these quotes in the default sample pipeline to compare the decisions.

| Quote | Who handles it? | Why? |
| --- | --- | --- |
| **KQ-0145** · Ironbridge Logistics | Automatic pricing | The customer supplied enough information for a standard configuration. |
| **KQ-0151** · Pennine Hotels Group | Estimator | The customer needs six fire doors. What width? Single or double leaf? |
| **KQ-0148** · Ashcombe Homes | Engineer | The requested single-leaf FD60 doorset is 1,150 mm wide. The standard range ends at 1,000 mm. |

## Adapt the demo

Would your engineers need to review the 1,150 mm door? Walk through a recent inquiry
with an estimator and compare three decisions.

- **What can we supply?** The [catalogue](priv/catalog/doorsets.json) sets dimensions, required components and prices.
- **Who can approve an exception?** The [quoting contract](lib/kestrow_sales/contracts/quoting.ex) defines who can approve a non-standard line.
- **How quickly must we respond?** EHOS checks the event history against the [sales process](lib/kestrow_sales/processes/inquiry_to_order.ex). In this example, sales has four hours to price every line or ask for missing details.

See [how quoting works](docs/quoting.md) and the [contract-first development guide](DEVELOPMENT.md#the-cycle-contract-first).

---

<!-- ehos_app:readme -->
This application runs on [EHOS](https://github.com/EmpoweredHouse/eh-os), a platform for the
software a company runs its business on. Its business rules are written as contracts, in
`lib/kestrow_sales/contracts/`. EHOS deploys it from what `ehos.yaml` declares, and every action
taken through it is authorised and recorded. [VISION.md](VISION.md) says what that means for this
application.

`ehos_app`, the template the application was generated from, writes this section, and an upgrade
of the template rewrites it. The rest of the file is the application's.

## Quick start

You need [mise](https://mise.jdx.dev), Docker, which runs PostgreSQL from `compose.yaml`, and
`ehosctl`, the command-line tool for EHOS:

```sh
mise use -g github:EmpoweredHouse/ehos-tools   # ehosctl
mise install                                    # the Erlang and Elixir .tool-versions pins
mix setup                                       # dependencies, the database, the assets
mix phx.server
```

The application answers at [localhost:4000](http://localhost:4000), and
its health checks at `localhost:4001/health/ready`. People sign in through EHOS;
locally, at the `/dev/sign-in` address the terminal prints ([DEVELOPMENT.md](DEVELOPMENT.md)), and
the tests sign in with a test credential.

## Everyday commands

| What | Command |
| --- | --- |
| Run the tests | `mix test` |
| Check everything before a commit | `mix precommit` |
| Check what CI checks, and have EHOS check `ehos.yaml` and the manifest | `ehosctl verify` |
| See the domain and its contracts as a tree | `mix ehos_contract.view --details` |
| Deploy a build | `ehosctl deploy kestrow-sales --env <env> --image <image> --manifest <file> [--graph <file>]…` |
| See whether the template, the engine or EHOS has a newer release | `ehosctl versions` |

How a change is made, built and deployed, step by step: [DEVELOPMENT.md](DEVELOPMENT.md).

## Read next

| Doc | What it holds |
| --- | --- |
| [VISION.md](VISION.md) | What the application is for, and what EHOS asks of it |
| [DEVELOPMENT.md](DEVELOPMENT.md) | The development cycle, contract first; running, building, deploying, upgrading |
| [ARCHITECTURE.md](ARCHITECTURE.md) | How a request flows, what starts in what order, what EHOS gives the application |
| [TESTING.md](TESTING.md) | How tests are run and written |
| [AGENTS.md](AGENTS.md) | The rules for coding agents, which hold for people too |

## What it is built on

| Part | What it is | Its docs |
| --- | --- | --- |
| [EHOS](https://github.com/EmpoweredHouse/eh-os) | The platform: identity, deployment, governance | Its [vision](https://github.com/EmpoweredHouse/eh-os/blob/main/docs/VISION.md), [architecture](https://github.com/EmpoweredHouse/eh-os/blob/main/docs/ARCHITECTURE.md) and [`ehos.yaml`](https://github.com/EmpoweredHouse/eh-os/blob/main/docs/ehos-yaml.md) |
| [`ehosctl`](https://github.com/EmpoweredHouse/ehos-tools/blob/main/packages/ehosctl/README.md) | The command-line tool: verify, deploy, call, upgrade | `ehosctl help <command>` |
| [`ehos_contract`](https://github.com/EmpoweredHouse/ehos_contract) | The contract engine: the domain and contract DSLs, dispatch, the event log | `deps/ehos_contract/packages/ehos_contract/docs/contract.md`, and the rest of `docs/` beside it |
| `ehos_contract_auth` | Verifies the credentials EHOS issues, and signs people in | `deps/ehos_contract_auth/packages/ehos_contract_auth/README.md` |
| `ehos_design` | The EmpoweredHouse design system, the default look | `deps/ehos_design/packages/ehos_design/README.md` |
| [`ehos_app`](https://github.com/EmpoweredHouse/ehos-tools) | The template, kept as a dependency so it can be upgraded | `deps/ehos_app/packages/ehos_app/README.md` |

The paths are under `deps/`, at the versions `mix.lock` holds, once `mix deps.get` has run.
<!-- /ehos_app:readme -->

## License

See [LICENSE](LICENSE).
