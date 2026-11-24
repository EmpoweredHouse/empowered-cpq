# KestrowSales

KestrowSales: every inquiry priced or answered with a question the same morning, by rules the
business can read.

> Dan, a site manager in Leeds, emails at 08:40 for twelve FD60 double-leaf doorsets with vision
> panels and panic bars. By 08:41 the quote is priced: the catalogue's rules added the fire-rated
> glass, the intumescent seals and the certified closers he did not think to name, and the
> installers it needs are fire door installers. An estimator confirms the site, asks field
> service when it could be installed, and sends it before nine. The schools trust that wrote
> "about 10 fire doors, standard size, some with glass" is not guessed at: an estimator gets the
> three questions to ask it, already written.

Kestrow & Sons Ltd makes engineered building products and installs them. Its sales desk turns an
inquiry, written however the customer writes, into a configured, priced quote, and an accepted
quote into an order its field service installs. KestrowSales is that desk's application. A reader
fills the quote's form from the customer's words and says how sure it is of each value; the
catalogue's rules, and only they, decide what the configuration is, what it is made of, what it
costs and who must install it. A line nothing stops is priced without a person; a person sees
only the lines that need one, and why.

That matters because a manufacturer that installs loses quotes to slowness and money to the line
nobody checked: a fire door quoted with standard glass, an FD60 leaf wider than the range allows.
Here the rules that catch those are the contract the process owner approves, and the engine
measures every quote against the promises made about it.

<!-- ehos_app:vision -->
## Where this application sits

KestrowSales is one part of a company's operating system built on
[EHOS](https://github.com/EmpoweredHouse/eh-os). EHOS turns business processes into applications
with explicit rules, controlled access and a traceable history of every action, around one
question: **does the deployed software still do what the company agreed it should do?** Tests say a
module works, and monitoring says a server is up. Neither notices an invoice that should have gone
out and did not, because code that never ran raises no error.

`ehos_app`, the template the application was generated from, writes this section, and an upgrade
of the template rewrites it. The vision of this application is the rest of the file.

What that asks of an EHOS application:

- **It owns one part of the business**: its process, its words, its rules and its data. No other
  application reads its data, and it reads no other's.
- **Its process is an agreement written as code**: a domain and a contract per process, in
  `lib/kestrow_sales/contracts/`, with the commands, the events they may emit, the rules that must
  hold, and the promises made to the person who owns the process ("within three days of a case
  being opened, it is filed or flagged for review"). That person approves the contract.
- **What happens is recorded in the same words**, and compared with the agreement for as long as
  the application runs: which declared steps never ran, what happened that nobody declared, which
  promises were broken.
- **People, other applications and AI agents use the same commands**, each within the authority
  EHOS gave them, and a fact another application needs leaves this one as an event it publishes.

The principles it inherits, from
[EHOS's vision](https://github.com/EmpoweredHouse/eh-os/blob/main/docs/VISION.md#platform-principles),
which its own principles below may narrow and never contradict:

1. A business outcome, not a technical action, is what counts as done.
2. This application owns its meaning, its rules and its authoritative data.
3. It cooperates through explicit contracts, and a change to one accounts for whoever depends on it.
4. People, applications and agents use the same governed commands, within their authority.
5. Automation stays within explicit boundaries; a defined exception needs a human decision.
6. Actions, decisions and outcomes are traceable to who made them, and why.
<!-- /ehos_app:vision -->

## The process it owns

Inquiry to order (`KestrowSales.Processes.InquiryToOrder`), owned by Kestrow's head of sales, who
approves its contracts. A run starts when an inquiry is received, by email or WhatsApp, and ends
when the order is handed over to field service, the customer declines, or the quote lapses
unanswered after its 14 days. Two promises are measured: every inquiry is priced, or the customer
asked for what is missing, within four hours; every quote sent is answered within 14 days.

## Who it is for

- **Estimators** receive inquiries, settle what the rules could not (a value missing, uncertain or
  incompatible) by asking the customer or correcting the line, confirm the site, record field
  service's installation estimate, send the quote, and record the customer's answer. It worked
  when the pipeline holds no line waiting for them.
- **Engineers** approve or reject the lines whose only reason is a non-standard size. It worked
  when no non-standard line waits for them.

## Principles

1. **The reader reads, the rules decide.** The reader, today a set of phrases and later a
   language model, fills the form and says how sure it is; it never prices, completes or judges a
   line. So a better reader changes how often a person is asked, never what a quote says.
2. **One rules engine, which knows no product.** The catalogue (`priv/catalog/doorsets.json`)
   holds the products and four kinds of rule: requires, excludes, range, qualification. A new
   product family is a change to the catalogue, not to the code.
3. **A person sees a line only with a reason.** Missing, uncertain or incompatible goes to an
   estimator, non-standard alone to an engineer, and every correction is checked by the same rules
   again: nobody overrides a rule by typing a price.
4. **Field service owns the installation.** Sales asks it for an estimate, which stays an
   estimate, hands it an order once, under an id sales gives, and reads the order's progress from
   it when asked, keeping no copy.

## What it will not do

- Send email or WhatsApp: sending a quote and the customer's answer are recorded, not sent.
- Discount: a price is list price, labour and margin.
- Read drawings or PDFs, or plan installations: crews, kitting and installation windows are
  `kestrow-field-service`'s.

## Where it is heading

The pages for estimators and engineers come next, then the language model's reader behind the
same behaviour. Still open: which fields of an inquiry are personal data, before real email
arrives, and the event delivery between the two applications that EHOS plans, which would let an
order's progress reach sales without a person asking.
