const test = require('node:test');
const assert = require('node:assert');

const { recipients, orderEmail, qar } = require('./email');

test('default address until a list is saved', () => {
  assert.deepStrictEqual(recipients(null), ['aflahadmin@gmail.com']);
  assert.deepStrictEqual(recipients({}), ['aflahadmin@gmail.com']);
});

test('saved list is cleaned and de-duplicated', () => {
  assert.deepStrictEqual(
    recipients({ orderEmails: [' A@x.qa', 'a@x.qa', 'bad', 'b@y.com'] }),
    ['a@x.qa', 'b@y.com'],
  );
  assert.deepStrictEqual(recipients({ orderEmails: [] }), []);
});

test('qar formats with grouping and two decimals', () => {
  assert.strictEqual(qar(1234.5), 'QAR 1,234.50');
  assert.strictEqual(qar(undefined), 'QAR 0.00');
});

test('order email has the details and escapes customer text', () => {
  const m = orderEmail('POU_000042', {
    customer: { name: 'Sara <b>', email: 's@x.qa', businessName: '' },
    address: { phone: '5555 1234', line1: 'Villa 3', zone: '66',
      area: 'West Bay', city: 'Doha' },
    lines: [
      { name: 'Groundnut Oil', variant: '1 L', quantity: 2, unitPrice: 30,
        unit: 'piece' },
      { name: 'Rice', variant: '5 kg', quantity: 1, unitPrice: 45,
        unit: 'box' },
    ],
    subtotal: 105, shipping: 0, total: 105,
    paymentMethod: 'Cash on Delivery',
  });
  assert.match(m.subject, /^New order POU_000042: QAR 105\.00 from Sara <b>$/);
  assert.match(m.text, /Groundnut Oil \(1 L\): 2 pieces x QAR 30\.00 = QAR 60\.00/);
  assert.match(m.text, /Rice \(5 kg\): 1 box/);
  assert.match(m.text, /Delivery: Free/);
  assert.match(m.text, /Payment: Cash on Delivery/);
  assert.match(m.html, /name="viewport"/);
  assert.match(m.html, /Open the order/);
  assert.match(m.text, /Villa 3, Zone 66, West Bay, Doha, Qatar/);
  assert.match(m.text, /https:\/\/admin\.aflah\.net\/orders\/POU_000042/);
  assert.ok(m.html.includes('Sara &lt;b&gt;'));
  assert.ok(!m.html.includes('Sara <b>'));
});

test('credit orders show the pay-by date', () => {
  const due = new Date('2027-01-15T00:00:00+03:00');
  const m = orderEmail('POU_000043', {
    customer: { name: 'Sara' },
    lines: [], subtotal: 50, shipping: 0, total: 50,
    paymentMethod: 'Credit',
    credit: { dueDate: { toDate: () => due } },
  });
  assert.match(m.text, /Payment: Credit, pay by 15 Jan 2027/);
  assert.ok(m.html.includes('Credit, pay by 15 Jan 2027'));
});

test('business orders name the business; missing phone is left out', () => {
  const m = orderEmail('POB_000001', {
    customer: { name: 'Khalid', businessName: 'Pearl Bakery' },
    lines: [], subtotal: 10, shipping: 20, total: 30,
  });
  assert.match(m.subject, /from Khalid \(Pearl Bakery\)/);
  assert.match(m.text, /Delivery: QAR 20\.00/);
  assert.ok(!m.text.includes('Phone:'));
});
