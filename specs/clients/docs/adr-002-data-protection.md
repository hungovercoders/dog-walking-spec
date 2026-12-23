# ADR-002: Who controls the data, and how long it is kept

## Status

Accepted, 23 December 2026.

## Context

The `clients` service holds names, phone numbers, email addresses, home
addresses, vets and emergency contacts. The `walks` service holds when
those homes are visited, and free text about it. That is personal data
under UK GDPR, so two decisions shape the rest of the system: who is
responsible for it, and what happens to it when a client leaves.

## Decision

**Controller.** This is a single-walker tool. The walker who runs the app
is the controller of their clients' data, and nobody operates it on their
behalf, so there is no processor agreement between walker and operator.
Letting other walkers sign up would make the operator a processor for each
of them, and needs a new decision first.

**Retention.**

| Data | Kept until |
| --- | --- |
| Client, their dogs, vet and emergency contact | The client is removed (`deleteClient`), which erases them at once |
| `notes` and `completion_notes` on a client's walks | The client is removed, in the same step |
| The walk itself: ids, times, length, status, cancel reason | The walker closes their account |
| Walk history tables in the `walks` data contract | The walker closes their account |
| Archived clients and dogs | Restored or removed. Archiving is not erasure |

What outlives a client holds only identifiers, times, durations and cancel
reasons. That is a promise of the walk-history contract, not an accident of
its schema: no name, contact detail, address or free text may be added to an
event or a history table.

An emergency contact is a person too. Their details go with the client's,
and the walker should tell them, or ask the client to, that they are held.

**Closing an account.** `closeAccount` deletes everything held for the walker,
walk history included. It comes before the sign-in is deleted in Clerk: the
other way round, nobody could sign in to finish the job. If the sign-in cannot
be deleted afterwards, what is left is an empty account, and closing it again is
harmless. Deleting a user directly in Clerk does not reach this system, so close
the account in the app first. With one walker, who runs the app, a webhook to
catch that is not worth keeping; it is needed before anyone else can sign up.

Backups are the exception to "at once": D1 Time Travel can restore the
database to a moment in the last 30 days (7 on Cloudflare's free plan), so
erased data is beyond use after that. After a restore, any removal made since
the restored moment has to be repeated.

## For the walker to do

- Accept [Clerk's Data Processing Addendum](https://clerk.com/legal/dpa) and
  note the transfer mechanism it names. Clerk holds only the walker's own
  sign-in, never client data.
- Do the same for [Cloudflare](https://www.cloudflare.com/cloudflare-customer-dpa/).
  The D1 database `dog-walking` is in the Western Europe region.
- Take the ICO's [data protection fee self-assessment](https://ico.org.uk/for-organisations/data-protection-fee/self-assessment/).
  UK sole traders who hold customer records usually have to pay it.

## Consequences

- The API erases walk notes when it removes a client, and a test guards that
  nothing identifying is left.
- The web app's privacy notice says the same thing in plain English.
