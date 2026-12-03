# People

Who the pages name. A credential EHOS issues names a person by an id, its subject, and nothing
more; EHOS keeps the company's people, their names among them, and the application reads them
(`needs.people: read` in `ehos.yaml`, eh-os D-81). This page holds what the code cannot say.

## How a name is read

- **A page asks `KestrowSales.People.names/1`**: every name EHOS holds, as a map from id to name,
  to name the person signed in and whoever acted on a quote (an engineer's `decided_by`). An id
  EHOS holds no name for is not in it; the page shows the role instead.
- **EHOS answers only once someone who manages people agrees**, for each environment. Until then
  `names/1` answers `{:error, :not_agreed}`, and the pages show roles.
- **The application reads as itself**, with its own credential (`EhosContract.Auth.Workload`,
  started where `config/runtime.exs` finds `EHOS_CLIENT_ID`), never as the person signed in.
- **`KestrowSales.People` is a behaviour.** In tests it is `KestrowSales.PeopleMock`, which
  answers as the real names over the people `config/test.exs` lists until a test expects it to
  answer otherwise: `{:error, :not_agreed}`, as EHOS does before someone who manages people
  agrees.
- **In development and tests the static directory answers** (`people_directory:` in
  `config/dev.exs` and `config/test.exs`). Development lists the Sales design's people: Ruth
  Ellison, estimator, `5e1a7c3b-2f4d-4e6a-9b8c-0d1e2f3a0001`, and Tom Hadley, engineer,
  `5e1a7c3b-2f4d-4e6a-9b8c-0d1e2f3a0002`. Sign in at `/dev/sign-in` with one of those as the
  subject to be that person.
- **The seed names nobody**: it acts as `:sample_data`, so seeded history has no person in it.
  The load (`mix kestrow_sales.load_demo`) acts as the people whose credentials it is given.

## Decisions

- **Names come from EHOS, not from a contract of this application.** EHOS already holds a
  person's name by their id, as field service reads it too. Rejected: a `people` contract whose
  administrator names an id, which duplicated EHOS and kept names, as plain text, in a log nobody
  can seal.

## Before the demonstration

- Someone who manages people at EHOS agrees to `people: read` for the demonstration's
  environment, or the pages show roles where the design shows names.
