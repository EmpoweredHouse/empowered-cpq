# People

Who the pages name. A credential EHOS issues carries a person's id, its subject, and nothing more
about them, so the application keeps the names itself: the contract
`lib/kestrow_sales/contracts/people.ex` is the specification, and this page holds what it cannot
say.

## How a name is given and read

- **An administrator names an id** (`name_person`, the role `kestrow-sales.administrator`), at
  `/api`; naming it again renames the person. The id is the subject of the person's credential,
  as EHOS issues it: the one `EhOsContract.Auth.Session.actor/2` answers for them.
- **A page reads every name** (`KestrowSales.People.names/1`, the query `people`), as a map from
  id to name, to name the person signed in and whoever acted on a quote. An id nobody named has
  no name; the page shows what it shows for a stranger.
- **The seed names the Sales design's people** under made-up ids (`KestrowSales.Seed`): Ruth
  Ellison, estimator, `5e1a7c3b-2f4d-4e6a-9b8c-0d1e2f3a0001`, and Tom Hadley, engineer,
  `5e1a7c3b-2f4d-4e6a-9b8c-0d1e2f3a0002`. In development, sign in at `/dev/sign-in` with one of
  those as the subject to be that person.

## Decisions

- **The application keeps the names, by the credential's id.** EHOS's credential carries no
  name. Rejected: a name typed on each page, which the log would hold as many times as it is
  typed.
- **A name is plain text, not `personal:`**, like the inquiry's contact: a personal field is
  sealed with a key the seed cannot reach yet (ehos-tools#646), and the seed names the
  demonstration's people. Rejected: sealing it now, which would leave the seed unable to name
  anyone.

## Gotchas

- `mix eh_os_contract.check` gives the notice `free-text-not-personal` for `named.full_name`, as
  for the inquiry's free text.
