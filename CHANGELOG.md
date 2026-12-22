# Changelog

All notable changes to this app are recorded here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow `pubspec.yaml`.

## [Unreleased]

### Added
- Tap the receipt photo to see it full screen: pinch or double-tap to zoom, swipe down to close.
- Type a bill in item by item, and add an item a scan missed ("Add item" under the items).
- Automatic receipt camera: on iPhone XS / XR and later, the camera reads the receipt live and shows its total floating over the viewfinder. When everything matches (the items add up to the subtotal, and the subtotal with taxes and charges to the total) it finishes by itself and builds the list from what it read: items, quantities, prices, taxes and total. No button to press; it asks to fit the whole receipt in the frame while the sums don't match, and to hold the phone steady only when it shakes.

### Changed
- Splitting starts on the items, with nobody to set up first. Every item has a circle for each person and a +: + adds someone new who had it, and tapping a circle ticks them on or off. An item nobody is ticked on is shared by everyone. The "Who's splitting?" card is gone.
- Names are optional. The round person button opens "Who's here?" to name, add or remove people, with names from earlier bills one tap away. Unnamed people are a colour on the items and "Person 2" in everyone's share and the shared message.
- A name takes up to 30 letters and a bill up to 20 people. A longer saved name is cut when it's added.
- Circles show two letters of a name: "Ma" for Maya, "MA" for Maya Ali, and never the same pair twice.
- With six or more people an item shows only who had it, and opens to show everyone.
- "Shared" and units nobody has yet are under the item's price.
- The receipt camera keeps reading until everything adds up, however long that takes, instead of giving up after about 10 seconds and using a photo or a partial reading. Once it matches, a soft light sweeps down the view and "Reading the receipt…" shows while it takes the receipt's picture.
- The bill no longer notes that its items are less than the receipt.
- The camera could read a receipt forever without finding its total: it hands over whole columns of text at once, which were treated as single lines. They are now split into lines.
- A total printed inside a box is read (its edges came through as extra characters), and receipts held at an angle to the camera are straightened like photos.
- Prices whose names the phone can't read (faint print) are still counted when they exactly fill the gap: items before the subtotal, charges after it, such as a faint "Tax". Before, the camera kept reading such a receipt forever.
- Receipts are read several ways (how the text splits into rows, where each price sits, prices without decimals, tax already included), and the reading whose items, subtotal, charges and total agree is kept. The usual reading still wins whenever it adds up.
- An opened item shows only the people to tap: the "Who had it" heading and its list of names ("Shared by everyone") are gone.
- No note when the items add up to more than the receipt's subtotal.
- Arabic: «الاستمرار في الفاتورة الحالية» for keeping the current bill.
- Sliding an item toward the start of the line now shows Edit and Delete side by side at its end, like Mail. They pull out of the card like a liquid drop, split apart and settle as two card-style buttons, Edit in orange and Delete in red. The slide stops once both show, and nothing happens until one is tapped; a long swipe no longer deletes. In Arabic the slide goes the other way and Delete stays the outer button.
- Item cards sit closer together, and the "Items" title above them is gone.
- The undo bar after deleting an item or removing a person has rounded ends and fades away after 2 seconds. Fixed: it used to stay on screen until something replaced it.
- Reworded Arabic text across the app ("تعيين" for assigning, "رجوع" for undo, "تم حذف" after a delete, and more). The camera now asks to point at the receipt, not just its total, and the hint says "Tap a person".
- Very large text sizes no longer break the bill page. Text grows with the phone's setting up to twice the normal size; from about 150% the total sits under the item count, "Scan again" and "From photos" stack, and each item puts its price under its name. The letters in the circles keep their size.
- Pressing a button no longer shows Android's ripple. As on iOS, words, icons and faces fade while held, cards darken slightly and filled buttons a bit more, and they come back when let go.
- Fixed: editing an item now turns the parts you changed orange again (its name, its quantity and price line, and its total). It never did after the screen was split into parts.
- The item sheet puts quantity and price side by side, shows the line total as you type, and points out each problem under its own field instead of one message for all.
- A price can use a comma as the decimal mark ("5,50"), as comma-decimal keyboards type it.
- Quantity is 1–999 and a price up to 9 digits before the decimal; letters, minus signs, "NaN" or "1e9" can't be typed or pasted in.
- An item far bigger than the rest of the bill (10 times the biggest, or over 100,000 on an empty bill) is checked once before it's added.
- Very large amounts no longer break the item row, and shares of 100,000 or more show short under the faces (120K, 4.5M), so the + stays in view.
- Names are optional. You start as P1; tapping + adds P2, P3… at once, so an even split is just tapping + until the count is right. Holding + opens a sheet to type names (Return adds and keeps it open). Holding a face names or removes that person. Unnamed people go by their number in shared messages.
- Saved names from earlier bills sit after the + as dotted faces: tap one to add that person, hold it to edit the saved name or stop suggesting it. Names you give are saved.
- The "N people" button shows from the first person.
- "Who's splitting?" is one compact card (36-point faces, title and count on one line). Scrolling down, the same card pins under the app bar; its title line and the names under the faces fold away with the scroll, leaving the faces and their shares. It replaces the separate slim bar.
- Requires iOS 16 or later.
- A new first step: one large "Scan receipt" card for the automatic camera, with "From photos" and "Type it in" beside it, and a thin bar showing how far along the bill is. Once there's a bill, a short summary shows its item count and total. A photo being read stays large under a scanning sweep.
- Swiping an item: the colour behind it has the card's rounded shape and says "Delete" or "Edit", and the phone ticks when letting go will act.
- After a scan, one page instead of numbered steps. The items show at once, and every item is shared by everyone until someone claims it, so the split always adds up to the receipt (items split by units still flag units nobody has).
- "Who's splitting?" starts with "Me" and holds any size of group in a sideways strip of faces; faces get two letters when first letters clash. Names stay up for the next one, names from earlier bills are one tap away (kept on the phone), and an even split can skip names and just set how many people there are.
- Assign by person: pick one or more faces, then tap what they had; tap again to undo. An item shows who had it (three faces, then "+N"); tapping it with nobody picked, or tapping its faces, opens it with every name and per-person choices, including splitting by units.
- Each face shows what that person pays. Once the faces scroll away they pin under the title as a slim bar, so you can switch who you're assigning for anywhere on the page; tap a picked face again to finish (no Done button). A line under the faces shows only while picking, or when units of an item have nobody. Long amounts widen their face instead of being cut off. Everyone's share is listed largest first, with what each person had and one "Share with the group" button at the end.
- Amounts are plain numbers, with no currency symbol anywhere in the app; the receipt's currency only sets the decimals (3 for dinars, none for yen) and the rounding. Messages shared with the group still say the currency once, on the total ("Our bill: 43.40 SAR").

### Removed
- The "Edited" label on an edited item, which made its card grow; the changed parts still turn orange.
- "· tap … again to finish" from the hint while someone is picked; it now just says "Tap what … had".
- The "Splitting evenly? Skip names, just set how many" link and its headcount control (+ does that now), and "Me" (which stayed Arabic after switching to English).
- From the bill page: the step bar, the "Your receipt" heading, the "Scanned" / "Typed in" line, the "Adds up to" line (the shares always add up; a warning still shows when units of an item have nobody) and the caption under "Share with the group".
- AI receipt scanning and its backend. Receipts are read only on the phone, so nothing about a bill leaves the device; the app no longer includes Firebase and is about a third smaller.

### Fixed
- An item no longer stops taking taps and long presses after it was slid open, such as to edit it.
- Splitting an item by units: someone's units can be raised after all are given out (they come from the one other person who has some, and the sheet says so), and someone set to none stays at none.
- Editing an item: changes apply when saved, not on every key (typing 12 passed through 1, which lost who had what), closing the sheet drops them, and it opens with the item as last edited instead of as scanned. Fixing only a name no longer moves an uneven total by a cent.
- Changing an item's quantity: more units can be given after raising it, which was ignored and could crash. Lowering it keeps the item with the people who had it instead of charging everyone.
- With large text, the unit sheet scrolls and its title wraps instead of being cut off.
- Holding + or − in the unit sheet no longer adds or removes one more on release.
- The bill's total matches the receipt's printed total when the receipt rounds its item prices, and everyone's share adds up to it. It was a few cents short.
- The camera could stay black after a receipt it couldn't read: the earlier camera was sometimes never stopped, and kept the camera from the next one. The scan screen also closes now if taking its photo fails in an unexpected way.
- A line just under another ("Tax" under "Service 12%") is no longer pulled into its row, which turned both into one wrong charge and lost the other amount.
- The camera finishes on receipts whose lines are rounded a few cents away from the printed subtotal. It used to give up and fall back to a partial reading, which could leave out the service charge.
- Receipts with "Qty  U.P  Item  Total" columns and Arabic names: the total on the right is the price, quantities are read, and totals printed with one decimal ("153.5") are no longer mistaken for the quantity. "Net Sales" is read as the subtotal and "Service12%" as the service charge.
- Receipts photographed at a slight angle no longer pair prices with the wrong item. This mostly affected Arabic receipts, whose names and prices sit at opposite edges.
- Receipts picked from your photos are read at full size. They were shrunk to about 810 × 1080 first, which misread small print and long receipts.
- A bill read by the automatic camera now keeps a picture of the receipt, shown in the bill card and full screen like a photo's.
- A photo that can't be read no longer throws away the bill being split: the error shows over it, and "Try again" reads the failed photo again.
- An item with several units that people share (2 teas between three) showed "2× Tea" for each of them; the count now shows only for someone who has those units.
- The group share text said "3× Beer" for someone given 1 of 3 beers; it now says how many units each person had.
- Receipts that print «الاجمالي» before VAT and the real total («المجموع النهائي») after it lost the VAT; the first amount is now read as the subtotal.
- On receipts with total, price and quantity columns, an item whose total was misread, or whose name sat slightly below its prices on a tilted photo, was dropped; prices and quantities no longer end up in item names, and a missing quantity is worked out from the price.
- An 8 that the scan read as a 0 (or a 0 read as an 8) in a price, the subtotal or the total is now corrected when the receipt's own sums show which amount it is.

## [1.1.0] - 2026-12-20

### Fixed
- People were charged for items nobody had assigned yet; unassigned items and their tax are no longer added to anyone's total.
- Removing a person who had units of an item assigned crashed the app.
- The "Restart" button on the error screen did nothing.
- Splits now add up exactly to the cent.
- Deleting or editing an item now updates the split results immediately.
- Clearer error messages when scanning fails.
- VoiceOver read each person chip's name twice and called it disabled; chips now read once, with their selected state.
- The note for a person with nothing assigned wrongly said they pay an equal portion; it now says they owe nothing yet.
- The combined-total picker now ticks people as you tap them.
- Scanning a new bill now resets everyone's totals straight away.

### Changed
- Receipts are scanned with AI through the `scanReceipt` backend (App Check and anonymous sign-in); the app no longer calls Gemini directly or needs any AI key. Builds take Firebase settings instead of `GEMINI_API_KEY`.
- Requires iOS 15 or later (was iOS 13), following the upgrade to Flutter 3.50.3.
- Sharing a split now works on iPad (the share sheet needs an anchor there).
- The Gemini API key is no longer stored in the source code.
- Deleting an item or removing a person happens at once, with Undo, instead of asking first.
- "Reset" is now "Start a new bill" and asks before clearing everything.
- The bill summary uses plain words (Items, each charge, Total) and checks the items against the receipt's subtotal.
- The scan error notice is now a soft, light card with a small icon, instead of a solid red box.
- Arabic wording is now formal Modern Standard Arabic: «الفاتورة» instead of the colloquial «الحساب», neutral step titles, and polite «يُرجى» in error messages.
- The English / العربية toggle stays in the top-right corner in both languages instead of jumping sides.

### Added
- Free scanning on the phone with Apple Vision, used when AI scanning is off, refused (daily limit, no scans left) or fails. It reads English and Arabic receipts, including Arabic digits, right-to-left layouts and Gulf, Egyptian and other Arab currencies.
- A bar at the bottom shows how much is not assigned yet, and turns green once everyone's shares add up to the total.
- "Share with the group" sends everyone's amount and items in one message.
- Arabic interface: the app switches to Arabic, right to left, when it scans an Arabic receipt (or when the phone is in Arabic), with a one-tap English/العربية toggle at the top. Everyday wording (الحساب، الأصناف، مَن طلب ماذا؟), proper Arabic plurals, amounts written as 14.50 ر.س, and the group message in Arabic too.
- Kuwaiti, Bahraini, Omani, Jordanian, Tunisian, Iraqi and Libyan amounts show three decimals.
- CI on every pull request and an automated TestFlight release workflow.
- Backend for receipt scanning (`scanReceipt` Cloud Function): no API key in the app, App Check, per-user limits and prepaid scan credits. Not used by the app yet.

## [1.0.0] - 2025-09

### Added
- First App Store release.
