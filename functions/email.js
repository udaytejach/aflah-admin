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

/** "15 Jan 2027" in Qatar time, from a Firestore Timestamp or Date. */
function day(value) {
  const d = value && typeof value.toDate === 'function' ? value.toDate() : value;
  if (!(d instanceof Date) || isNaN(d)) return '';
  return d.toLocaleDateString('en-GB', {
    day: 'numeric', month: 'short', year: 'numeric', timeZone: 'Asia/Qatar',
  });
}

/** e.g. "Cash on Delivery" or "Credit, pay by 15 Jan 2027". */
function paymentText(o) {
  const due = o.credit && o.credit.dueDate ? day(o.credit.dueDate) : '';
  if (o.paymentMethod === 'Credit') {
    if (due) return `Credit, pay by ${due}`;
    if (o.credit && o.credit.days) return `Credit, ${o.credit.days} days`;
  }
  return o.paymentMethod || '';
}

function lineAmount(l) {
  return (Number(l.unitPrice) || 0) * (Number(l.quantity) || 0);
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
  const payment = paymentText(o);
  const items = lines.reduce((n, l) => n + (Number(l.quantity) || 0), 0);
  const subject = `New order ${id}: ${qar(o.total)} from ${who}`;

  const text = [
    `New order ${id}`,
    '',
    `Customer: ${who}`,
    phone ? `Phone: ${phone}` : null,
    customer.email ? `Email: ${customer.email}` : null,
    `Deliver to: ${addressText(address)}`,
    `Payment: ${payment}`,
    '',
    ...lines.map((l) =>
      `- ${l.name}${l.variant ? ` (${l.variant})` : ''}: ${quantity(l)} x ` +
      `${qar(l.unitPrice)} = ${qar(lineAmount(l))}`),
    '',
    `Subtotal: ${qar(o.subtotal)}`,
    `Delivery: ${Number(o.shipping) ? qar(o.shipping) : 'Free'}`,
    `Total: ${qar(o.total)}`,
    '',
    `Open the order: ${link}`,
  ].filter((l) => l !== null).join('\n');

  // Email clients need tables and inline styles; one column reads well on
  // phones and widens to 600px on a computer.
  const brand = '#7A1F24';
  const muted = '#6B6B6B';
  const font = "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;";
  const label = `${font}font-size:11px;letter-spacing:.6px;text-transform:uppercase;color:${muted};padding:0 0 2px;`;
  const value = `${font}font-size:15px;line-height:21px;color:#1F1F1F;padding:0 0 14px;`;
  const detail = (name, v) => v ? `
          <tr><td style="${label}">${esc(name)}</td></tr>
          <tr><td style="${value}">${v}</td></tr>` : '';
  const itemRows = lines.map((l) => `
          <tr>
            <td style="${font}padding:12px 0;border-bottom:1px solid #EEE9E4;vertical-align:top">
              <div style="font-size:15px;line-height:20px;color:#1F1F1F;font-weight:600">${esc(l.name)}</div>
              <div style="font-size:13px;line-height:19px;color:${muted}">${esc([l.variant, `${quantity(l)} × ${qar(l.unitPrice)}`].filter(Boolean).join(' · '))}</div>
            </td>
            <td style="${font}padding:12px 0 12px 12px;border-bottom:1px solid #EEE9E4;vertical-align:top;text-align:right;white-space:nowrap;font-size:15px;color:#1F1F1F">${esc(qar(lineAmount(l)))}</td>
          </tr>`).join('');
  const sum = (name, v, strong) => `
          <tr>
            <td style="${font}padding:${strong ? '10px' : '4px'} 0 0;font-size:${strong ? '17px' : '14px'};color:${strong ? '#1F1F1F' : muted};font-weight:${strong ? 700 : 400}">${name}</td>
            <td style="${font}padding:${strong ? '10px' : '4px'} 0 0;font-size:${strong ? '17px' : '14px'};color:#1F1F1F;font-weight:${strong ? 700 : 400};text-align:right;white-space:nowrap">${v}</td>
          </tr>`;

  const html = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="x-apple-disable-message-reformatting">
<title>${esc(subject)}</title>
</head>
<body style="margin:0;padding:0;background:#F4F1EC">
<div style="display:none;max-height:0;overflow:hidden">${esc(`${qar(o.total)} · ${items} item${items === 1 ? '' : 's'} · ${payment}`)}</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#F4F1EC">
  <tr><td align="center" style="padding:16px 8px">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:600px;background:#FFFFFF;border-radius:12px;overflow:hidden">
      <tr><td style="background:${brand};padding:20px 20px 18px">
        <div style="${font}font-size:12px;letter-spacing:2px;color:#F3D9DB;font-weight:700">AFLAH</div>
        <div style="${font}font-size:22px;line-height:28px;color:#FFFFFF;font-weight:700;padding-top:6px">New order received</div>
        <div style="${font}font-size:14px;color:#F3D9DB;padding-top:2px">${esc(id)}</div>
      </td></tr>
      <tr><td style="padding:20px 20px 4px">
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#FAF7F3;border-radius:10px">
          <tr>
            <td style="${font}padding:14px 16px">
              <div style="font-size:12px;color:${muted}">Order total · ${items} item${items === 1 ? '' : 's'}</div>
              <div style="font-size:26px;line-height:32px;font-weight:700;color:#1F1F1F">${esc(qar(o.total))}</div>
              <div style="font-size:14px;line-height:20px;font-weight:600;color:${brand};padding-top:2px">${esc(payment)}</div>
            </td>
          </tr>
        </table>
      </td></tr>
      <tr><td style="padding:16px 20px 0">
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0">${detail('Customer', esc(who))}${detail('Phone', phone ? `<a href="tel:${esc(phone.replace(/[^\d+]/g, ''))}" style="color:#1F1F1F;text-decoration:none">${esc(phone)}</a>` : '')}${detail('Email', customer.email ? `<a href="mailto:${esc(customer.email)}" style="color:#1F1F1F;text-decoration:none">${esc(customer.email)}</a>` : '')}${detail('Deliver to', esc(addressText(address)))}
        </table>
      </td></tr>
      <tr><td style="padding:4px 20px 0">
        <div style="${font}font-size:11px;letter-spacing:.6px;text-transform:uppercase;color:${muted};border-bottom:1px solid #EEE9E4;padding-bottom:8px">Items</div>
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0">${itemRows}
        </table>
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin-top:8px">${sum('Subtotal', esc(qar(o.subtotal)))}${sum('Delivery', Number(o.shipping) ? esc(qar(o.shipping)) : 'Free')}${sum('Total', esc(qar(o.total)), true)}
        </table>
      </td></tr>
      <tr><td style="padding:24px 20px 24px">
        <a href="${esc(link)}" style="${font}display:block;background:${brand};color:#FFFFFF;text-decoration:none;text-align:center;font-size:16px;font-weight:600;padding:14px 16px;border-radius:8px">Open the order</a>
      </td></tr>
    </table>
    <div style="${font}font-size:12px;line-height:18px;color:#9A948D;padding:14px 16px;max-width:560px">You get this email because you are on the new order email list in AFLAH admin → Settings.</div>
  </td></tr>
</table>
</body>
</html>`;

  return { subject, text, html };
}

module.exports = { DEFAULT_EMAIL, recipients, orderEmail, qar };
