import json, re, sys
# Regenerate: python3 tool/catalog_from_pdf.py tool/catalog_seed.json
# (barcode, description, price, category, subcategory) — transcribed from
# "Aflah Tech Trading- Product List for Website.pdf" (pages 1-4, rows in order).
ROWS = [
("8906047000190","Pure & Sure Organic Coffee Powder Bold-200Gms",16.00,"Tea & Coffee","Organic"),
("8906047000206","Pure & Sure Organic Filter Coffee Powder Smooth-200Gms",19.00,"Tea & Coffee","Organic"),
("8906047000411","Pure & Sure Organic Tea Powder-250Gms",18.00,"Tea & Coffee","Organic"),
("8906047000343","Pure & Sure Organic Basmati Rice-1kg",18.00,"Rice","Organic"),
("8906047000213","Pure & Sure Organic Moong Dal-500Gms",10.00,"Pulses","Organic"),
("8906047000237","Pure & Sure Organic Chana Dal-500Gms",8.00,"Pulses","Organic"),
("8906047000510","Pure & Sure Organic Masoor Dal-500Gms",9.00,"Pulses","Organic"),
("8906047000244","Pure & Sure Organic Toor Dal-500Gms",12.00,"Pulses","Organic"),
("8906047000589","Pure & Sure Organic Kidney Beans-500Gms",12.00,"Pulses","Organic"),
("8906047000534","Pure & Sure Organic Kabuli Chana-500Gms",13.00,"Pulses","Organic"),
("8906047001562","Pure & Sure Organic Ragi Flour-500Gms",6.50,"Flours","Organic"),
("8906047001579","Pure & Sure Organic Rice Flour-500Gms",6.00,"Flours","Organic"),
("8906047001586","Pure & Sure Organic Jowar Flour-500Gms",6.50,"Flours","Organic"),
("8906047001609","Pure & Sure Organic Besan Flour-500Gms",8.50,"Flours","Organic"),
("8906047002057","Pure & Sure Organic Jaggery Powder-500Gms",9.50,"Flours","Organic"),
("8906047001777","Pure & Sure Organic Cocoa Powder-200Gms",36.00,"Bakery","Organic"),
("8906047002170","Pure & Sure Organic Moringa Powder-100Gms",15.00,"Super Food","Organic"),
("8906047002255","Pure & Sure Organic Ashwagandha Powder-100Gms",22.00,"Super Food","Organic"),
("8906047001357","Pure & Sure Organic Chia Seeds-150Gms",10.00,"Super Food","Organic"),
("8906047001142","Pure & Sure Organic Flax Seeds-150Gms",8.00,"Super Food","Organic"),
("8906047001494","Pure & Sure Organic Kodo Millet-500Gms",10.00,"Millet","Organic"),
("8906047001500","Pure & Sure Organic Foxtail Millet-500Gms",10.00,"Millet","Organic"),
("8906047001524","Pure & Sure Organic Banyard Millet-500Gms",10.00,"Millet","Organic"),
("8906047001531","Pure & Sure Organic Little Millet-500gms",11.00,"Millet","Organic"),
("8906047001128","Pure & Sure Organic Quinoa Seeds-500Gms",13.00,"Millet","Organic"),
("8906047001746","Pure & Sure Organic Vanilla Powder-10Gms",41.00,"Bakery","Organic"),
("8906047001968","Pure & Sure Desi Ghee-250ml",28.00,"Ghee","Organic"),
("8906047001227","Pure & Sure Organic Coconut Oil-500ml",25.00,"Cold Pressed Oils","Organic"),
("8906047000626","Pure & Sure Organic Sunflower Oil-1ltr",26.00,"Cold Pressed Oils","Organic"),
("8906047000596","Pure & Sure Organic Mustard Oil-1ltr",24.00,"Cold Pressed Oils","Organic"),
("8906047001364","Pure & Sure Organic Sesame Oil-1ltr",30.00,"Cold Pressed Oils","Organic"),
("8906047000497","Pure & Sure Organic Groundnut oil-1ltr",30.00,"Cold Pressed Oils","Organic"),
("8906047000022","Pure & Sure Organic Turmeric Powder-100Gms",10.00,"Spices","Organic"),
("8906047000039","Pure & Sure Organic Chilli Powder-100Gms",11.00,"Spices","Organic"),
("8906047000046","Pure & Sure Organic Black Pepper Whole-100Gms",10.00,"Spices","Organic"),
("8906047000121","Pure & Sure Organic Fennel Seeds-100Gms",10.00,"Spices","Organic"),
("8906047000169","Pure & Sure Organic Cumin Whole-100Gms",11.00,"Spices","Organic"),
("8906047000077","Pure & Sure Organic Cardamom Whole-50Gms",18.00,"Spices","Organic"),
("8906047000015","Pure & Sure Organic Coriander Powder-100Gms",8.00,"Spices","Organic"),
("8906047000060","Pure & Sure Organic Cinnamon Bark-50Gms",8.00,"Spices","Organic"),
("8906047000053","Pure & Sure Organic Black Pepper Powder-100Gms",11.00,"Spices","Organic"),
("8906047002262","Pure & Sure Organic Cinnamon Powder-50Gms",11.00,"Spices","Organic"),
("8906047004143","Pure & Sure Organic Clove Whole-100Gms",13.00,"Spices","Organic"),
("8906047004433","Pure & Sure Saffron Kashmiri-3Gms",89.00,"Spices","Organic"),
("","Aflah Toor Dal-500Gms",12.00,"Pulses","General Grocery"),
("","Aflah Organic Kidney Beans-500Gms",12.00,"Pulses","General Grocery"),
("","Aflah Organic Kabuli Chana-500Gms",13.00,"Pulses","General Grocery"),
("","Aflah Organic Ragi Flour-500Gms",6.50,"Flours","General Grocery"),
]
U='https://images.unsplash.com/photo-{}?auto=format&fit=crop&w=900&q=80'
CATS = [  # id, name, description, image
("tea-coffee","Tea & Coffee","Organic tea and coffee powders for your daily cup.","1447933601403-0c6688de566e"),
("rice","Rice","Organic long-grain basmati rice.","1586201375761-83865001e31c"),
("pulses","Pulses","Organic and everyday dals, beans and chana.","1515543904379-3d757afe72e4"),
("flours","Flours","Organic flours and jaggery powder.","1509440159596-0249088772ff"),
("bakery","Bakery","Organic cocoa and vanilla for baking.","1606914501449-5a96b6ce24ca"),
("super-food","Super Food","Organic seeds and powders: moringa, ashwagandha, chia and flax.","1490474418585-ba9bad8fd0ea"),
("millet","Millet","Organic millets and quinoa.","1574323347407-f5e1ad6d020b"),
("ghee","Ghee","Pure desi ghee.","1471193945509-9ad0617afabf"),
("cold-pressed-oils","Cold Pressed Oils","Organic cold-pressed cooking oils.","1474979266404-7eaacbcd87c5"),
("spices","Spices","Organic whole and ground spices, and Kashmiri saffron.","1596040033229-a9821ebd058d"),
]
CAT_ID = {name: cid for cid, name, _, _ in CATS}
CAT_IMG = {cid: U.format(img) for cid, _, _, img in CATS}

def size(s):
    m = re.fullmatch(r'(\d+(?:\.\d+)?)\s*(gms?|kg|ml|ltr)', s.strip(), re.I)
    if not m: raise SystemExit(f'bad size {s!r}')
    n, u = m.group(1), m.group(2).lower()
    return f"{n} {'g' if u.startswith('gm') else 'kg' if u=='kg' else 'ml' if u=='ml' else 'L'}"

def slug(s): return re.sub(r'-+','-',re.sub(r'[^a-z0-9]+','-',s.lower().replace('&','and'))).strip('-')

products = []
for i,(bc, desc, price, cat, sub) in enumerate(ROWS):
    name, sz = desc.rsplit('-', 1)
    name = name.strip().replace('Groundnut oil', 'Groundnut Oil')
    brand = 'Aflah' if name.startswith('Aflah') else 'Pure & Sure'
    label = size(sz)
    cid = CAT_ID[cat]
    tags = (['Organic'] if 'Organic' in name else []) + (['Cold-Pressed'] if cid == 'cold-pressed-oils' else [])
    pid = slug(name)
    assert pid not in {p['id'] for p in products}, pid
    products.append({
        'id': pid, 'name': name, 'brand': brand, 'subcategory': sub,
        'categoryId': cid,
        'shortDescription': f'{brand} · {label}',
        'description': '', 'region': '',
        'imageUrls': [CAT_IMG[cid]],
        'variants': [{'label': label, 'price': price, 'sku': bc, 'stock': 100}],
        'badge': None, 'isBestseller': False, 'isActive': True,
        'tags': tags, 'sortOrder': i + 1,
    })
# Sub-categories per category, in order of first appearance in the list.
SUBS = {}
for p in products:
    SUBS.setdefault(p['categoryId'], [])
    if p['subcategory'] not in SUBS[p['categoryId']]:
        SUBS[p['categoryId']].append(p['subcategory'])
cats = [{'id': cid, 'name': name, 'shortName': name, 'description': d,
         'imageUrl': U.format(img), 'isActive': True, 'sortOrder': k + 1,
         'subcategories': SUBS.get(cid, ['Organic'])}
        for k,(cid,name,d,img) in enumerate(CATS)]
json.dump({'source': 'Aflah Tech Trading - Product List for Website.pdf',
           'categories': cats, 'products': products}, open(sys.argv[1],'w'), indent=2, ensure_ascii=False)
from collections import Counter
print(len(cats),'categories,',len(products),'products'); print(Counter(p['categoryId'] for p in products))
print(Counter(p['subcategory'] for p in products))
