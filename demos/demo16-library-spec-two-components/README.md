# Demo 16 — one contract, two very different components that each satisfy it

This is the demo for the idea that a library spec is an *interface*: it says what must be true, not how to
achieve it, and more than one component can meet it in genuinely different ways. The domain is one everyone
knows from the outside, booking a seat, so nobody has to be taught the rules before they can watch the
checker enforce them.

## The contract: the rules everyone already knows

`booking_contract.allium` is the venue's published spec. Eight obligations, all things you would say from
your own experience of booking a flight, train, cinema seat or gig, written over what anyone can observe
about a booking (does it hold a seat, has it been paid for, has it been released):

```
contract SeatBooking
  entity Event        entity Booking        entity Customer
  ...eleven observable properties...
  expects capacity_respected    means sold(e) <= capacity(e)
  expects sold_never_negative   means sold(e) >= 0
  expects paid_needs_seat       means paid(b) implies reserved(b)
  expects paid_matches_price    means paid(b) implies amount(b) = price(b)
  expects reserved_before_event means reserved(b) implies booked_at(b) <= event_time(b)
  expects released_frees_seat   means released(b) implies (not reserved(b))
  expects within_hold_limit     means seats_held(c) <= hold_limit(c)
  expects seats_held_nonneg     means seats_held(c) >= 0
end
```

Three entities, eleven observable properties, eight invariants. The contract says nothing about *how* a
booking is made.

## Two components, each its own way

`hold_then_confirm.allium` is the model with the **countdown timer**: you pick a seat, it is reserved for
you at once, and you have a few minutes to pay before it is released. Four steps, `hold`, `confirm`,
`cancel`, `expire`, and the seat leaves the pool at `hold`, before any money changes hands (pessimistic).

`instant_confirm.allium` is the model with **no timer**: there is no holding step, you try to book and in
one atomic step the seat is taken, payment is made and you are confirmed, or nothing happens and you get
told it is gone. Two steps, `book` and `cancel`, and the seat is taken at payment (optimistic).

These are not cosmetic variations. They have different actions, different lifecycles, different moments at
which a seat leaves the pool. Yet the checker confirms both meet every one of the eight obligations:

```
$ allium analyse hold_then_confirm.allium
HoldThenConfirm SATISFIES contract `venue/SeatBooking` (all eight, every action checked)

$ allium analyse instant_confirm.allium
InstantConfirm SATISFIES contract `venue/SeatBooking` (all eight, every action checked)
```

That is the interface working as an interface: the venue states the rules once, and any component that
keeps them, however it is built, is accepted.

## The feature that breaks one of them

`instant_confirm_bug.allium` is the instant component with a new feature bolted on: a **VIP override** so a
concierge can always seat a VIP, even a sold-out show. The engineer copied `book` and dropped the
`sold(e) + 1 <= capacity(e)` guard so it can never be turned away. That one missing check means the venue
can now sell more seats than it has:

```
$ allium analyse instant_confirm_bug.allium
InstantConfirmVip does NOT satisfy contract `venue/SeatBooking`:
action `vip_override` does not preserve expectation `capacity_respected`, it can reach a
state that violates it. Obligation: `sold(e) <= capacity(e)`.
```

It names the new action and the single obligation it breaks. In production this is two people arriving for
the same seat on the night; here it is caught the moment the action is written, against a lightweight
artefact, before any code.

## What "every action checked" means here

Each of these actions touches three entities at once, a booking, for an event, by a customer. The verdict
is a real check of every action against every obligation, not a declaration that stays green because the
work was skipped. (Making that sound for multi-entity actions needed a fix to the checker, which is what
this demo drove out: an action that overbooks or charges without a seat is now caught, not waved through.)

Run `./check.sh` to see all three verdicts.

## Files

```
booking_contract.allium   the venue's published contract: 3 entities, 11 properties, 8 obligations
hold_then_confirm.allium  the countdown-timer component (hold/confirm/cancel/expire) -> SATISFIES
instant_confirm.allium    the atomic-booking component (book/cancel)                 -> SATISFIES
instant_confirm_bug.allium the atomic component + a VIP override that overbooks       -> REFUSED
check.sh                  show all three verdicts
```

Needs a v4-capable `allium` with behavioural cross-module checking (the current `v4` build). Set
`ALLIUM=/path` if it is not on your PATH.
