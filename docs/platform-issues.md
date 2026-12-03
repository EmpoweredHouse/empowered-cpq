# Platform issues

What this application asked of the platform it runs on (`AGENTS.md`, "The platform is ours"), and
what changes here once each is fixed. `/ehos-app:retro` keeps it. It holds what an issue means
here, not its state: `gh issue view <link>` says that.

A row that ends with one of this repository's pull requests, in italics, names a workaround that
pull request brings: true once it merges.

## Open

| Issue | What is wrong | What changes here when it is fixed |
| --- | --- | --- |
| not filed yet: event delivery between applications | No event crosses between applications, and none can call another as itself, so field service is called from pages with the person's credential, never from an effect | The handover becomes an effect, or a publication field service subscribes to, and an order's progress can reach sales as events |
| not filed yet: no public question "may this person?" | The engine offers no public call that asks the Authorizer whether an actor may issue a command without issuing it, so `KestrowSales.Quoting` reads the credential's capabilities itself before it calls field service, and that refusal leaves no row in the Authorizer's record | The pre-check asks the Authorizer, and is recorded like every other decision |
| not filed yet: an effect cannot ask whether its fact is recorded | An effect that keys what it records (`owner: :self`) learns that its fact is there only by recording it again, after its outside call. So `read_inquiry` reads the quote's row through its query's module, around the engine's query permission, to ask no reader for an inquiry read already | The effect asks the engine before it calls the reader, and the query's `by:` holds for every reader of it |
| [ehos-tools#646](https://github.com/EmpoweredHouse/ehos-tools/issues/646) | The seed gets no master key, and the template configures none | An inquiry's text and contact details can be marked personal, and the seed can still record them |

## Done

| Issue | What changed here |
| --- | --- |
| [ehos-tools#449](https://github.com/EmpoweredHouse/ehos-tools/issues/449) | The move to `ehos_app` 0.44.0 took the template's `ci.yml` whole and dropped the CI App from `review.yml`; `mix.exs`, `mix.lock` and the Dockerfile name `ehos_contract`, which is public, so no workflow asks for a token |
