import { initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore, Timestamp } from 'firebase-admin/firestore';
import { onDocumentCreated, onDocumentUpdated } from 'firebase-functions/v2/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';

import {
  createEmailProvider,
  createSmsProvider,
} from './providers/notification_provider';

initializeApp();
const db = getFirestore();
const UNCLAIMED_DAYS = 3;

async function writeSmsLog(data: {
  orderNo?: string;
  bookingId?: string;
  mobile?: string;
  email?: string;
  type: 'readySms' | 'bookingReminder' | 'unclaimedSms' | 'emailReceipt';
  message: string;
  success: boolean;
  provider: string;
  error?: string;
}) {
  await db.collection('sms_logs').add({
    orderNo: data.orderNo ?? '',
    bookingId: data.bookingId ?? '',
    mobile: data.mobile ?? '',
    email: data.email ?? '',
    type: data.type,
    message: data.message,
    success: data.success,
    provider: data.provider,
    error: data.error ?? '',
    createdAt: FieldValue.serverTimestamp(),
  });
}

/** 1. Send an SMS when an order's status changes to Ready. */
export const onOrderReady = onDocumentUpdated('orders/{orderNo}', async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!before || !after) return;

  if (before.status === 'ready' || after.status !== 'ready') return;

  const orderNo = String(after.orderNo ?? event.params.orderNo);
  const mobile = String(after.mobile ?? '');
  const message = `Your laundry (Order #${orderNo}) is ready for pickup.`;

  const sms = createSmsProvider();
  const result = await sms.sendSms({ to: mobile, message });

  await writeSmsLog({
    orderNo,
    mobile,
    type: 'readySms',
    message,
    success: result.success,
    provider: result.provider,
    error: result.error,
  });
});

/** 2. Schedule / send a booking reminder when a booking is created. */
export const onBookingCreated = onDocumentCreated('bookings/{bookingId}', async (event) => {
  const data = event.data?.data();
  if (!data) return;

  const mobile = String(data.mobile ?? '');
  const slot = String(data.slot ?? '');
  const typeLabel = data.type === 'pickup' ? 'doorstep pickup' : 'drop-off';
  const dateObj = data.date instanceof Timestamp ? data.date.toDate() : new Date();
  const dateStr = dateObj.toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
  });
  const message = `Reminder: your Rinsr ${typeLabel} is scheduled for ${dateStr} (${slot}).`;

  const sms = createSmsProvider();
  const result = await sms.sendSms({ to: mobile, message });

  await writeSmsLog({
    bookingId: event.params.bookingId,
    mobile,
    type: 'bookingReminder',
    message,
    success: result.success,
    provider: result.provider,
    error: result.error,
  });
});

/** 3. Daily check that sends another SMS for orders Ready for more than 3 days. */
export const checkUnclaimedOrders = onSchedule(
  { schedule: 'every day 09:00', timeZone: 'Asia/Manila' },
  async () => {
    const cutoff = Timestamp.fromDate(
      new Date(Date.now() - UNCLAIMED_DAYS * 24 * 60 * 60 * 1000),
    );
    const snap = await db
      .collection('orders')
      .where('status', '==', 'ready')
      .where('readyAt', '<=', cutoff)
      .get();

    const sms = createSmsProvider();
    for (const doc of snap.docs) {
      const d = doc.data();
      if (d.unclaimedNotifiedAt) continue;

      const orderNo = String(d.orderNo ?? doc.id);
      const mobile = String(d.mobile ?? '');
      const message =
        `Reminder: your laundry (Order #${orderNo}) has been ready for pickup for over 3 days.`;
      const result = await sms.sendSms({ to: mobile, message });

      await writeSmsLog({
        orderNo,
        mobile,
        type: 'unclaimedSms',
        message,
        success: result.success,
        provider: result.provider,
        error: result.error,
      });
      if (result.success) {
        await doc.ref.update({ unclaimedNotifiedAt: FieldValue.serverTimestamp() });
      }
    }
  },
);

/** 4. Send an email receipt when requested for an order with an email address. */
export const onEmailReceiptRequested = onDocumentCreated(
  'email_requests/{requestId}',
  async (event) => {
    const data = event.data?.data();
    if (!data) return;

    const orderNo = String(data.orderNo ?? '');
    const email = String(data.email ?? '').trim();
    if (!email) return;

    const subject = `Rinsr Receipt - Order #${orderNo}`;
    const message = String(
      data.body ?? `Thank you for choosing Rinsr! Total for Order #${orderNo}: ${data.totalText ?? ''}`,
    );

    const mailer = createEmailProvider();
    const result = await mailer.sendEmail({ to: email, subject, text: message });

    await writeSmsLog({
      orderNo,
      email,
      type: 'emailReceipt',
      message,
      success: result.success,
      provider: result.provider,
      error: result.error,
    });
  },
);
