<div align="center">

**Chapter 3:**

**Demonstrating the Mobile Application**

</div>

---

## VIII. User Interface Manual

The Rinsr mobile application provides a unified workflow for three user groups—**Shop Owners**, **Shop Staff**, and **Customers**—using a clean teal-aqua and soft-linen visual theme designed for clarity and touch accuracy. Every screen supports full-screen vertical scrolling (`SingleChildScrollView` or `ListView`), generous touch targets, and clear inline feedback so routine laundry shop operations take only a few taps without leaving the application.

The subsections below present a step-by-step guide to operating Rinsr across staff/owner management screens and accountless customer self-service screens. All figures were captured directly from the live Rinsr Flutter application UI.

---

### A. Signing In and Role-Based Entry

1. Open the Rinsr mobile application to view the **Login** screen featuring the **Rinsr** brand mark (`RinsrLogo`), subtitle *"Sign in to manage orders"*, **Email** and **Password** text fields, and a password-visibility eye toggle (**Figure 1**).
2. **Shop Owners and Shop Staff:** Enter the registered **Email** and **Password**, then tap **Sign in**. `AuthGate` checks the user's role in Firebase Authentication and Firestore (`owner` or `staff`) and routes directly to the Dashboard with role-appropriate tabs and shortcuts. If the password is forgotten, tap **Forgot password?** to trigger a password reset email.
3. **Customers (No Account Required):** Tap the **Customer? Check your order status** card at the bottom of the screen to open customer self-service directly for order tracking, drop-off/pickup booking, and service rating.

<div align="center">

![Figure 1. Login Screen](chapter3_images/01_login_screen.png)

**Figure 1.** Login Screen

</div>

The Login screen serves as the single entry point for Rinsr. Staff and owners authenticate with email and password inside the central login card, while customers bypass login altogether through the bottom self-service shortcut card without creating an account.

---

### B. Navigating the Dashboard and Shortcuts

The Dashboard (`Home` tab) is the first screen displayed after staff or owner login (**Figure 2**). It updates in real time through `StreamBuilder` and `Provider` listeners and automatically dispatches SMS reminders for laundry items left unclaimed for more than three days when opened.

1. Inspect the top bar showing the compact **Rinsr** logo, the signed-in role badge (**Owner** or **Staff**), the current date, and the **Sign out** icon button.
2. Check the **Upcoming Bookings Alert Banner** at the top (e.g., *"4 upcoming bookings need attention"*) showing the earliest unfulfilled booking and a **View** button that jumps straight to **Bookings**.
3. Review the **Weather Forecast Card** (`Sunny · 31°C` in normal operation, a rain advisory when rain is forecast, or **Weather unavailable** when offline as shown in **Figure 3**).
4. Review **Today's income**, **Orders today**, and the four **Orders by status** counters (**Received**, **Washing**, **Drying**, **Ready**). Tapping any of the four status cards switches to the **Orders** tab pre-filtered to that status.
5. Tap **+ New order** to open the **New order** form, tap any item under **Recent orders** to inspect it, use the bottom shortcut cards (**Bookings** for all shop users; **Feedback** and **Settings** for **Owner** only), or switch main tabs via the bottom `NavigationBar` (**Home**, **Orders**, **Customers**, and **Reports** for **Owner** only).

<div align="center">

![Figure 2. Owner Dashboard (Default View)](chapter3_images/02_dashboard_owner.png)

**Figure 2.** Owner Dashboard (Default View)

</div>

The Owner Dashboard provides an immediate operational overview, displaying active booking alerts, the live weather forecast card, daily revenue and order counters, clickable status cards, the primary **+ New order** action, recent orders, and full four-tab navigation (**Home**, **Orders**, **Customers**, **Reports**).

<div align="center">

![Figure 3. Staff Dashboard (Weather Unavailable Fallback & Role-Scoped Navigation)](chapter3_images/03_dashboard_weather_fallback.png)

**Figure 3.** Staff Dashboard (Weather Unavailable Fallback & Role-Scoped Navigation)

</div>

This figure demonstrates both graceful offline handling and role-based access control. When the weather forecast cannot be retrieved, the amber card displays *"Weather unavailable — Normal turnaround is used for estimated ready dates."* Additionally, the **Reports** tab and owner shortcuts (**Feedback**, **Settings**) are hidden from **Staff** accounts, leaving only **Home**, **Orders**, and **Customers**.

---

### C. Creating an Order (Main Transaction)

1. Tap **+ New order** from the Dashboard, **Orders**, or a pending booking row in **Bookings** (**Figure 4**).
2. Enter the **Customer name**, 11-digit **Mobile number (for the SMS)**, and optional **Email (optional, for the receipt)**. (When launched from a booking, these customer fields are pre-filled automatically.)
3. Choose a **Service** from the dropdown (`Wash & fold`, `Wash, dry & fold`, or `Dry only`), enter **Weight (kg)** alongside the shop's read-only **Price per kg**, and optionally select a **Pickup date** with the calendar picker.
4. Review the **Estimated ready** weather banner automatically computed from the shop forecast (`Rain expected, 1 extra drying day added.` when rain is predicted).
5. Toggle the **Rush service** `Switch` if expedited handling is needed (`+₱50` fee added automatically to the total), and pick the **Payment status & method** (`Unpaid`, `Paid · GCash`, `Paid · Bank transfer`, or `Paid · Cash`).
6. Verify the live total bar at the bottom (`₱190`) and tap **Create order** to save the order as **Received**, link any originating booking, and send the automatic order confirmation SMS inside the app. If required inputs are missing or invalid (**Figure 5**), inline red error messages and a top error banner highlight the fields that need correction before saving.

<div align="center">

![Figure 4. New Order Form (Weather Rain Adjustment & Rush Service)](chapter3_images/04_new_order_screen.png)

**Figure 4.** New Order Form (Weather Rain Adjustment & Rush Service)

</div>

The New Order form serves as the main transaction screen in Rinsr. It automatically computes the total price from weight, shop rate, and rush fee, adjusts the estimated ready date when rain is forecast, allows upfront payment recording across **GCash**, **Bank transfer**, and **Cash**, and remains smoothly scrollable on compact screens.

<div align="center">

![Figure 5. New Order Form (Validation Error State)](chapter3_images/05_new_order_error.png)

**Figure 5.** New Order Form (Validation Error State)

</div>

When invalid data is submitted, the form blocks creation and surfaces a top validation banner along with field-level `FieldError` messages beneath the empty name, short 7-digit mobile number (`0912 345`), and non-positive weight (`0`), guiding staff to correct entries before saving.

---

### D. Managing Orders, Status Progression, and Automatic SMS Alerts

1. Open the **Orders** tab from the bottom `NavigationBar` (**Figure 6**).
2. Locate an order using the live search bar (*"Search by name or order number"*) or tap horizontal `FilterChip` pills (**All**, **Received**, **Washing**, **Drying**, **Ready**, **Picked up**). Orders are sorted by promised pickup date, with visual **Rush** and **Unclaimed** tags highlighting urgent or overdue (>3 days ready) items alongside payment chips (`Paid · Cash`, `Paid · GCash`, `Paid · Bank transfer`, or `Unpaid`).
3. Tap an order card to open **Order Status** (**Figure 7**), showing complete customer/order metrics and the vertical five-step `StatusTimeline` (**Received**, **Washing**, **Drying**, **Ready**, **Picked up**).
4. Tap the primary bottom action button (**Mark as Washing**, **Mark as Drying**, **Mark as Ready**) to advance the laundry one stage at a time. When moved to **Ready**, Rinsr automatically sends the pickup-ready SMS directly inside the app via Android `SmsManager` (or the configured notification gateway) without switching to an external messaging app, then opens **Notification Messages** (**Figure 8**).
5. On **Notification Messages**, inspect the delivery result cards for **Ready SMS**, **Order confirmation SMS**, and **Email receipt**. If cellular signal or SIM service fails (**Figure 9**), tap **Retry** beneath the red error card to resend immediately without leaving the order flow.

<div align="center">

![Figure 6. Orders List Screen](chapter3_images/06_orders_list.png)

**Figure 6.** Orders List Screen

</div>

The Orders List displays all transactions sorted by urgency and promised date. Staff can filter by status chips, search by name or order number, spot **Rush** and **Unclaimed** items at a glance, verify payment methods (`Cash`, `GCash`), and tap any card to manage its lifecycle.

<div align="center">

![Figure 7. Order Status Screen at Ready Stage](chapter3_images/07_order_status_ready.png)

**Figure 7.** Order Status Screen at Ready Stage

</div>

The Order Status screen displays detailed order metrics and the visual progress timeline. Once an order reaches **Ready**, Rinsr enforces its receipt-gating rule by prompting staff with an *"Issue receipt required"* notice and presenting **Issue receipt** as the primary action before **Picked up** can be recorded.

<div align="center">

![Figure 8. Notification Messages (Automatic SMS Sent)](chapter3_images/08_notification_messages_sent.png)

**Figure 8.** Notification Messages (Automatic SMS Sent)

</div>

The Notification Messages screen confirms that both the **Order confirmation SMS** and **Ready SMS** were dispatched automatically to the customer's mobile number (`09171234561`), eliminating the need to copy messages into an external SMS app.

<div align="center">

![Figure 9. Notification Messages (Delivery Error and Retry)](chapter3_images/09_notification_messages_error.png)

**Figure 9.** Notification Messages (Delivery Error and Retry)

</div>

When SIM dispatch fails (such as missing cellular signal), Rinsr preserves the order status, surfaces a descriptive error card (*"SMS could not be sent — No cellular signal or active SIM service found."*), and provides a one-tap **Retry** button alongside the **Issue receipt** bottom action.

---

### E. Digital Receipt, Payment Method Selection, and Pickup Confirmation

1. From **Order Status** or **Notification Messages**, tap **Issue receipt** (or **View receipt** / **Issue / View receipt**) to open the **Receipt** screen (**Figure 10**).
2. Inspect the itemized digital receipt header (**Rinsr** logo, order number, date, weight, price per kilo, rush fee, and total) alongside **Payment status**, **Payment method**, and **Receipt status**.
3. If the order is still **Unpaid**, select the customer's chosen payment channel under **Choose payment method** using the interactive chips: **GCash**, **Bank transfer**, or **Cash**.
4. Tap **Issue receipt (\<method>)** (e.g., **Issue receipt (Bank transfer)**) to record payment, mark **Receipt status** as **Issued**, email a receipt copy if the customer provided an email address, and unlock pickup completion (**Figure 11**).
5. Tap the newly unlocked **Mark as Picked up** button, then confirm inside the **Mark as Picked up?** `AlertDialog` (**Figure 12**) by tapping **Mark as picked up** (or **Cancel** to abort without changes). Confirming sets the order status to **Picked up** (**Figure 13**), awards a loyalty stamp to the customer's record, and sends an automatic pickup thank-you SMS.

<div align="center">

![Figure 10. Receipt Screen with Payment Method Selection](chapter3_images/10_receipt_payment_methods.png)

**Figure 10.** Receipt Screen with Payment Method Selection

</div>

The Receipt screen displays the itemized bill and payment controls. Staff select **GCash**, **Bank transfer**, or **Cash** using `SelectableChip` buttons and tap **Issue receipt (Bank transfer)** to finalize billing before release.

<div align="center">

![Figure 11. Issued Receipt Unlocking Pickup Completion](chapter3_images/11_receipt_issued.png)

**Figure 11.** Issued Receipt Unlocking Pickup Completion

</div>

After the receipt is issued, **Payment status** updates to **Paid**, **Payment method** records **Bank transfer**, **Receipt status** turns green (**Issued**), the green **Receipt issued** banner appears, and the **Mark as Picked up** button becomes active.

<div align="center">

![Figure 12. Confirm Pickup Dialog](chapter3_images/12_confirm_pickup_dialog.png)

**Figure 12.** Confirm Pickup Dialog

</div>

Tapping **Mark as Picked up** opens a modal `AlertDialog` that requires explicit confirmation (*"The customer has received the laundry. This is the last step, so please confirm to avoid an accidental change."*), preventing accidental completion before the laundry is handed over.

<div align="center">

![Figure 13. Order Status After Pickup Completion](chapter3_images/13_order_status_completed.png)

**Figure 13.** Order Status After Pickup Completion

</div>

Once pickup is confirmed, all five timeline stages complete, the top badges display **Picked up**, **Paid**, and **Receipt issued**, and the green **Completed** banner confirms that the transaction is closed and recorded.

---

### F. Managing the Booking Schedule and Handover Status

1. Tap the **Upcoming Bookings** alert banner on the Dashboard or the **Bookings** shortcut card to open the **Bookings** schedule (**Figure 14**).
2. Switch dates using the **<** / **>** arrows, the calendar date picker in the top card, or the horizontal quick-jump pills showing days with bookings and their counts (e.g., `Dec 6 (6)`).
3. Review each two-hour time slot (`8–10 AM`, `10 AM–12 PM`, `1–3 PM`, `3–5 PM`, `5–7 PM`) along with its capacity badge (`1 of 3 booked`, `2 of 3 booked`, or `Full`).
4. Update physical handover progress directly on each card: tap **Mark dropped off** (for store drop-offs) or **Mark picked up** (for doorstep pickups) to toggle the card from **Pending drop-off** / **Pending pickup** to **Dropped off** / **Picked up**.
5. Convert bookings cleanly without duplicates:
   - Unlinked bookings show **+ Create order** (`Elena Cruz`).
   - Bookings linked to an active order display the order chip (`Order #1003 · Received`) and replace the button with **View order #1003** (`R. Lim`).
   - Bookings whose linked order is already completed (**Picked up**) disable the button as **Done · Order #0997** (`A. Bautista`) so no duplicate order can be created.

<div align="center">

![Figure 14. Bookings Schedule Screen](chapter3_images/14_bookings_schedule.png)

**Figure 14.** Bookings Schedule Screen

</div>

The Bookings Schedule organizes customer reservations by date and time slot while tracking drop-off/pickup handover state and linked orders. It prevents double order creation by changing **+ Create order** into **View order** for active orders and locking it as **Done** once the order is picked up.

---

### G. Customer Directory, Loyalty Tracking, and Archiving

1. Open the **Customers** tab from the bottom `NavigationBar` (**Figure 15**).
2. Toggle between **Active (6)** and **Archived (1)** chips, or filter records with the search bar (*"Search by name or mobile number"*).
3. Monitor each customer's circular initials avatar, contact number, and loyalty progress bar (`N of 10 stamps`, turning green with **Discount ready!** once the configured stamp threshold is reached).
4. Tap **+ Add customer** to register a new customer, or tap any customer card to open the **Edit customer** modal bottom sheet (**Figure 16**).
5. Edit customer details and tap **Save customer**, or tap **Archive customer** (or **Restore customer** when viewing archived records) to hide inactive customers non-destructively while keeping their loyalty stamps and past orders intact.

<div align="center">

![Figure 15. Customers Directory with Active/Archived Filters and Loyalty Bars](chapter3_images/15_customers_list.png)

**Figure 15.** Customers Directory with Active/Archived Filters and Loyalty Bars

</div>

The Customers screen lists customer contact records alongside visual loyalty stamp progress bars and active/archived segmented counts, immediately highlighting customers eligible for a loyalty discount (*"Discount ready!"*).

<div align="center">

![Figure 16. Edit Customer and Archive Modal Bottom Sheet](chapter3_images/16_customer_archive_sheet.png)

**Figure 16.** Edit Customer and Archive Modal Bottom Sheet

</div>

Tapping a customer row opens an in-context modal sheet where staff can update name or email details or choose **Archive customer**. Because records are archived rather than permanently deleted, customer histories and loyalty balances remain safe and restorable.

---

### H. Owner-Only Reports, Private Feedback, and Shop Settings

The **Reports**, **Customer feedback**, and **Settings** screens are restricted to **Owner** accounts via both UI gating and Firestore security rules.

1. **Reports** (**Figure 17**): Open the **Reports** tab, choose **Day**, **Week**, or **Month** using the `SegmentedButton`, inspect total period revenue (`₱1,440`), **Orders per status** progress bars, and the seven-day **Daily income** bar chart (`fl_chart`), then tap **Export as PDF** to generate and share a printable summary report.
2. **Customer feedback** (**Figure 18**): Open **Feedback** from the Owner Dashboard to view the overall average star rating (**4.2** across 5 reviews) and private customer comments tied to order numbers and dates.
3. **Shop settings** (**Figure 19**): Open **Settings** from the Owner Dashboard to update **Price per kilo (₱)**, **Rush fee (₱)**, **Bookings per slot**, **Stamps for discount**, and **Shop location** (used for live OpenWeatherMap lookups), then tap **Save settings**.

<div align="center">

![Figure 17. Owner Reports Screen (Week View & Bar Chart)](chapter3_images/17_reports_owner.png)

**Figure 17.** Owner Reports Screen (Week View & Bar Chart)

</div>

The Owner Reports screen aggregates financial and operational metrics using a **Day / Week / Month** segmented control, horizontal status bars, a seven-day `fl_chart` income bar chart, and a one-tap **Export as PDF** generator.

<div align="center">

![Figure 18. Owner Customer Feedback Screen](chapter3_images/18_customer_feedback_owner.png)

**Figure 18.** Owner Customer Feedback Screen

</div>

The Customer Feedback screen displays the shop's average star score alongside private customer comments linked to specific order numbers, giving the owner actionable service insights before issues escalate publicly.

<div align="center">

![Figure 19. Owner Settings Screen](chapter3_images/19_settings_owner.png)

**Figure 19.** Owner Settings Screen

</div>

The Settings screen centralizes configurable business rules—per-kilo pricing, rush fees, slot capacity, loyalty stamp thresholds, and shop location—updating calculations across order creation, booking slots, customer rewards, and weather lookups.

---

### I. Customer Self-Service Flow (No Account Required)

Customers interact with Rinsr directly from **Customer? Check your order status** on the Login screen without creating an account.

1. **Check my order** (**Figure 20**): Enter the **Order number** (`1002`) and **Mobile number** (`09171234561`) used at drop-off, then tap **Check status** to view live progress along the five-step `StatusTimeline`, service summary, and the weather-adjusted **Estimated ready** advisory. From the bottom actions, customers can proceed to **Book a drop-off or pickup** or rate completed laundry.
2. **Book a service** (**Figure 21**): Choose **Drop-off at shop** or **Doorstep pickup**, select one of the next five days, and choose an available two-hour slot. Time slots that are already full display **Full** and elapsed slots on the current day display **Past**—both are visually muted and non-clickable. Fill in **Your name**, **Mobile number**, and **Pickup address** (when doorstep pickup is selected), then tap **Confirm booking**.
3. **Booking confirmed** (**Figure 22**): View the confirmation card with the generated **Booking ID** (`BK-1007`), service type, date, slot, and a green indicator confirming that an SMS notification was automatically sent inside the app (**SMS sent to 09171234561**).
4. **Rate our service** (**Figure 23**): Tap one to five stars (**Very good**), type an optional private comment for the owner, tap **Submit feedback**, and view the **Loyalty stamps** 10-slot card (`7 of 10` — *"3 more orders and you get a discount on your next one."*).

<div align="center">

![Figure 20. Customer Check My Order Screen](chapter3_images/20_check_my_order.png)

**Figure 20.** Customer Check My Order Screen

</div>

The Check My Order screen verifies both the order number and mobile number before displaying real-time progress across the five laundry stages along with any rain-adjusted ready date notice, giving customers live visibility without requiring a login account.

<div align="center">

![Figure 21. Customer Book a Service Screen](chapter3_images/21_book_service.png)

**Figure 21.** Customer Book a Service Screen

</div>

The Book a Service screen lets customers switch between shop drop-off and doorstep pickup, pick a date, and reserve an open slot. Slots that have reached capacity (**Full**) or elapsed (**Past**) are automatically disabled so customers only select valid times.

<div align="center">

![Figure 22. Customer Booking Confirmed Screen](chapter3_images/22_booking_confirmed.png)

**Figure 22.** Customer Booking Confirmed Screen

</div>

Immediately after saving the booking in a conflict-free transaction, the Booking Confirmed screen summarizes all reservation details, confirms automatic in-app SMS dispatch (**SMS sent to 09171234561**), and links directly to order tracking.

<div align="center">

![Figure 23. Customer Rate Our Service & Loyalty Stamps Screen](chapter3_images/23_rate_service_stamps.png)

**Figure 23.** Customer Rate Our Service & Loyalty Stamps Screen

</div>

The Rate Our Service screen combines a five-star interactive rating and private owner comment box with a visual 10-stamp loyalty card, encouraging repeat visits while channeling honest service feedback directly to the shop owner.

---

## IX. Feature Highlights

Rinsr translates the operational goals identified in Chapters 1 and 2 into a practical, user-centered mobile experience. Each core and refined feature addresses specific pain points experienced by shop owners, staff, and customers.

### 1. Accountless Customer Self-Service and Role-Based Staff/Owner Access
- **Summary:** Staff and owners authenticate into role-scoped interfaces (**Owner** sees **Reports**, **Feedback**, and **Settings**; **Staff** sees operational order, customer, and booking workflows), while customers look up orders, book slots, view loyalty progress, and rate service using only their order number and mobile number.
- **How It Improves User Experience:** Customers avoid the friction of creating passwords or remembering another account just to track a wash, while owners protect sensitive income reports, private feedback, and pricing rules from unauthorized edits.

### 2. Smart Booking Calendar with Past/Full Slot Protection and Handover Tracking
- **Summary:** Customers reserve two-hour **Drop-off at shop** or **Doorstep pickup** slots up to the shop's configured capacity (`bookingsPerSlot`). Time slots past their start time render as non-clickable **Past** chips, maxed-out slots render as **Full**, and staff track physical handover on the schedule via **Pending drop-off/pickup** → **Dropped off** / **Picked up** toggles.
- **How It Improves User Experience:** Eliminates double bookings and frustrating walk-in queues, prevents invalid bookings on elapsed hours, and clears up confusion for staff over whether a scheduled customer has actually arrived or been collected.

### 3. Real-Time Booking Alerts and Duplicate-Order Prevention
- **Summary:** Whenever upcoming unfulfilled bookings exist, the Dashboard displays a prominent alert banner linking straight to **Bookings**. Each booking tracks its linked `orderNo`: once converted to an order, **+ Create order** turns into **View order #...**, and once that order is **Picked up**, the button locks permanently as **Done · Order #...**.
- **How It Improves User Experience:** Staff never overlook incoming doorstep pickups or drop-offs, and the shop cannot accidentally create duplicate laundry tickets for an order that is already in progress or finished.

### 4. Automated Order Pricing, Rush Toggles, and Scrollable Forms
- **Summary:** On the **New order** screen, selecting weight and toggling **Rush service** calculates the total instantaneously (`weightKg * pricePerKg + rushFee`) using live owner settings. All forms and dashboards use whole-screen scrollable containers with clear inline validation messages.
- **How It Improves User Experience:** Removes mental arithmetic errors and handwritten ticket disputes, speeds up counter intake during busy hours, and ensures no button or input is cut off on smaller Android phones.

### 5. Weather-Aware Turnaround Estimation with Graceful Offline Fallback
- **Summary:** Rinsr queries live OpenWeatherMap forecasts for the configured `shopLocation` and adds one extra drying day whenever rain is predicted (`id < 600`, precipitation probability `>= 0.5`, or `rain.3h > 0`), surfacing the advisory on both **New order** and **Check my order**. If the network or API is unavailable, it displays **Weather unavailable** and falls back safely to standard turnaround.
- **How It Improves User Experience:** Sets realistic customer expectations during rainy weather instead of creating unannounced delays, while ensuring poor shop connectivity never blocks order creation.

### 6. Receipt-Gated Completion and Multi-Method Payment Tracking
- **Summary:** Moving an order from **Ready** to **Picked up** requires an issued receipt first (`receiptIssued == true`), followed by a confirmation dialog. On the digital receipt, staff record exact payment methods across **GCash**, **Bank transfer**, and **Cash** (or mark **Unpaid** during intake and settle at pickup).
- **How It Improves User Experience:** Guarantees that every released laundry batch has a finalized payment and receipt record, prevents premature status taps, and matches real Philippine laundry shop payment workflows (**GCash**, **Bank transfer**, **Cash**).

### 7. Automatic In-App SIM SMS Dispatch and Retry Recovery
- **Summary:** Rinsr dispatches concise, GSM-7 SMS alerts automatically inside the app—without launching an external messaging client—using Android `SmsManager` on order creation, ready-for-pickup, booking confirmation, pickup completion, and 3-day unclaimed reminders, alongside detailed status and **Retry** recovery on **Notification Messages**.
- **How It Improves User Experience:** Staff save significant time by eliminating manual copy-pasting to SMS apps, customers receive timely status updates automatically, and temporary signal drops are easily retried in one tap.

### 8. Non-Destructive Customer Archiving and 10-Stamp Loyalty Card
- **Summary:** Rather than deleting inactive customer profiles, staff archive and restore customers between **Active** and **Archived** views. Completed pickups automatically increment the customer's loyalty count toward the configured discount target (`10` stamps), rendered as progress bars for staff and a visual 10-circle stamp card for customers.
- **How It Improves User Experience:** Protects historical audit trails, phone numbers, and stamp balances from accidental permanent deletion while rewarding customer loyalty transparently.

### 9. Owner Analytics, Visual Charts, PDF Export, and Private Feedback
- **Summary:** Owners monitor **Day**, **Week**, and **Month** revenue, order status distribution, and seven-day bar charts (`fl_chart`), export formatted PDF statements (`pdf` and `printing`), and read private 1–5 star ratings and comments tied to individual orders.
- **How It Improves User Experience:** Transforms raw shop transactions into clear visual insights and shareable financial records while giving customers a private channel to share service concerns directly with the owner before turning to public reviews.

---

### Feature-to-User Benefit Summary

| Feature Area | Primary User(s) | Problem Addressed | Experience Improvement |
| :--- | :--- | :--- | :--- |
| Accountless Customer Portal | Customers | Account sign-up friction | Instant tracking, booking, and rating via order + mobile number |
| Slot Capacity, Past Guards & Alerts | Customers, Staff | Double bookings, missed pickups | Non-clickable `Past`/`Full` slots, handover status, dashboard alerts |
| Order-Linked Booking Lock | Staff | Duplicate orders per booking | Switches `+ Create order` to `View order` or disabled `Done` |
| Auto Pricing & Scrollable UI | Staff | Manual math errors & clipped views | Live `₱` totals, rush fee toggle, full-screen scrolling on all devices |
| Weather-Based Ready Estimate | Staff, Customers | Unforeseen rain drying delays | Automatic `+1` day advisory when rain is forecast; offline fallback |
| Receipt Gate & Payment Methods | Staff, Owner | Unpaid releases & limited payment logs | Requires **Issue receipt** before **Picked up** across **GCash**, **Bank transfer**, **Cash** |
| Automatic In-App SMS + Retry | Staff, Customers | Leaving app to text manually | Auto-sent native SIM SMS on lifecycle events with one-tap `Retry` |
| Customer Archive & Loyalty Card | Staff, Customers | Accidental record deletion | Safe `Archive`/`Restore` preserving history + 10-stamp progress |
| Reports, PDF & Private Feedback | Owner | Blind spots in revenue & service quality | Charts, PDF exports, and private order-linked feedback reviews |
