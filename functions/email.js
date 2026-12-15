// Builds the "new order" email. No Firebase here, so it is easy to test.

const DEFAULT_EMAIL = 'aflahadmin@gmail.com';
const ADMIN_URL = 'https://admin.aflah.net';

/** The saved list from settings/notifications, or the default address. */
function recipients(settings) {
  const list = settings && Array.isArray(settings.orderEmails)
    ? settings.orderEmails
    : null;
  if (!list) return [DEFAULT_EMAIL];
  const ok = list
    .map((e) => String(e).trim().toLowerCase())
    .filter((e) => /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(e));
  return [...new Set(ok)];
}

/** e.g. "QAR 1,234.50". */
function qar(value) {
  const n = Number(value) || 0;
  return 'QAR ' + n.toLocaleString('en-US', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  });
}

function esc(value) {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function quantity(line) {
  const n = Number(line.quantity) || 0;
  const box = line.unit === 'box';
  return `${n} ${box ? (n === 1 ? 'box' : 'boxes') : (n === 1 ? 'piece' : 'pieces')}`;
}

function addressText(a) {
  if (!a) return '';
  return [
    a.line1,
    a.line2,
    a.zone || a.area ? `Zone ${a.zone ?? ''}, ${a.area ?? ''}` : '',
    a.city ? `${a.city}, Qatar` : '',
  ].filter((p) => p && String(p).trim()).join(', ');
}

/** Subject, plain text and HTML for the order [o] with id [id]. */
function orderEmail(id, o) {
  const customer = o.customer || {};
  const address = o.address || {};
  const lines = Array.isArray(o.lines) ? o.lines : [];
  const who = customer.businessName
    ? `${customer.name || ''} (${customer.businessName})`.trim()
    : customer.name || address.name || 'A customer';
  const phone = address.phone || customer.phone || '';
  const link = `${ADMIN_URL}/orders/${encodeURIComponent(id)}`;
  const subject = `New order ${id}: ${qar(o.total)} from ${who}`;

  const text = [
    `New order ${id}`,
    '',
    `Customer: ${who}`,
    phone ? `Phone: ${phone}` : null,
    customer.email ? `Email: ${customer.email}` : null,
    `Deliver to: ${addressText(address)}`,
    `Payment: ${o.paymentMethod || ''}`,
    '',
    ...lines.map((l) =>
      `- ${l.name}${l.variant ? ` (${l.variant})` : ''}: ${quantity(l)} x ` +
      `${qar(l.unitPrice)} = ${qar((Number(l.unitPrice) || 0) * (Number(l.quantity) || 0))}`),
    '',
    `Subtotal: ${qar(o.subtotal)}`,
    `Delivery: ${Number(o.shipping) ? qar(o.shipping) : 'Free'}`,
    `Total: ${qar(o.total)}`,
    '',
    `Open the order: ${link}`,
  ].filter((l) => l !== null).join('\n');

  const cell = 'padding:6px 8px;border-bottom:1px solid #eee;';
  const rows = lines.map((l) => `
      <tr>
        <td style="${cell}">${esc(l.name)}${l.variant ? `<br><span style="color:#777">${esc(l.variant)}</span>` : ''}</td>
        <td style="${cell}text-align:center">${esc(quantity(l))}</td>
        <td style="${cell}text-align:right">${esc(qar(l.unitPrice))}</td>
        <td style="${cell}text-align:right">${esc(qar((Number(l.unitPrice) || 0) * (Number(l.quantity) || 0)))}</td>
      </tr>`).join('');

  const html = `<!DOCTYPE html>
<html><body style="font-family:Arial,Helvetica,sans-serif;color:#222;margin:0;padding:24px;background:#f6f6f2">
  <div style="max-width:600px;margin:0 auto;background:#fff;border-radius:8px;padding:24px">
    <h2 style="margin:0 0 4px;color:#2f5d3a">New order ${esc(id)}</h2>
    <p style="margin:0 0 16px;color:#555">${esc(qar(o.total))} &middot; ${esc(o.paymentMethod || '')}</p>
    <table style="width:100%;font-size:14px;margin-bottom:16px">
      <tr><td style="color:#777;width:110px">Customer</td><td>${esc(who)}</td></tr>
      ${phone ? `<tr><td style="color:#777">Phone</td><td>${esc(phone)}</td></tr>` : ''}
      ${customer.email ? `<tr><td style="color:#777">Email</td><td>${esc(customer.email)}</td></tr>` : ''}
      <tr><td style="color:#777;vertical-align:top">Deliver to</td><td>${esc(addressText(address))}</td></tr>
    </table>
    <table style="width:100%;border-collapse:collapse;font-size:14px">
      <tr style="background:#f0f3ee">
        <th style="${cell}text-align:left">Item</th>
        <th style="${cell}">Qty</th>
        <th style="${cell}text-align:right">Price</th>
        <th style="${cell}text-align:right">Amount</th>
      </tr>${rows}
      <tr><td colspan="3" style="padding:6px 8px;text-align:right">Subtotal</td><td style="padding:6px 8px;text-align:right">${esc(qar(o.subtotal))}</td></tr>
      <tr><td colspan="3" style="padding:6px 8px;text-align:right">Delivery</td><td style="padding:6px 8px;text-align:right">${Number(o.shipping) ? esc(qar(o.shipping)) : 'Free'}</td></tr>
      <tr><td colspan="3" style="padding:6px 8px;text-align:right"><b>Total</b></td><td style="padding:6px 8px;text-align:right"><b>${esc(qar(o.total))}</b></td></tr>
    </table>
    <p style="margin:24px 0 0">
      <a href="${esc(link)}" style="background:#2f5d3a;color:#fff;text-decoration:none;padding:10px 18px;border-radius:6px;display:inline-block">Open the order</a>
    </p>
  </div>
  <p style="text-align:center;color:#999;font-size:12px">Sent by AFLAH to the new order email list in admin &rarr; Settings.</p>
</body></html>`;

  return { subject, text, html };
}

module.exports = { DEFAULT_EMAIL, recipients, orderEmail, qar };
