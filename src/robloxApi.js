// Busca no site do Roblox o que um usuário está vestindo e quanto vale cada peça.
// Roda no programa (no seu PC), porque o jogo no Studio não consegue acessar o site do Roblox.
//
// Valor de cada peça:
//   limited antigo (Limited / LimitedUnique) -> RAP (preço médio de revenda); se não tiver, menor preço à venda
//   limited UGC (Collectible)                -> menor preço de revenda; se não tiver, preço original
//   à venda                                  -> preço da loja
//   fora de venda                            -> último preço conhecido (marcado como "fora de venda")
//   partes do corpo e animações              -> preço do pacote (bundle) delas, contado 1 vez
//     (é aqui que aparecem Headless e Korblox)
//
// Usa só endpoints públicos (sem login). Guarda tudo em cache pra não bater no limite do Roblox.

const BODY_TYPES = new Set([17, 27, 28, 29, 30, 31, 79]); // cabeça, tronco, braços, pernas, cabeça dinâmica
const ANIM_TYPES = new Set([48, 49, 50, 51, 52, 53, 54, 55, 56, 61]); // animações (vêm em pacote)

class Cache {
  constructor(ttlMs) { this.ttl = ttlMs; this.map = new Map(); }
  get(k) {
    const e = this.map.get(k);
    if (!e) return undefined;
    if (Date.now() - e.t > this.ttl) { this.map.delete(k); return undefined; }
    return e.v;
  }
  set(k, v) { this.map.set(k, { v, t: Date.now() }); if (this.map.size > 5000) this.map.delete(this.map.keys().next().value); return v; }
}

export class RobloxApi {
  constructor({ fetchImpl = globalThis.fetch, log = () => {} } = {}) {
    this.fetch = fetchImpl;
    this.log = log;
    this.csrf = '';
    this.users = new Cache(30 * 60_000);
    this.outfits = new Cache(5 * 60_000);
    this.items = new Cache(60 * 60_000);
    this.rap = new Cache(60 * 60_000);
    this.bundles = new Cache(6 * 60 * 60_000);
  }

  async json(url, opts = {}, retry = true) {
    const headers = { Accept: 'application/json', ...(opts.body ? { 'Content-Type': 'application/json' } : {}), ...(this.csrf ? { 'x-csrf-token': this.csrf } : {}) };
    const res = await this.fetch(url, { ...opts, headers });
    // POST no site do Roblox pede um token: a 1ª resposta (403) traz ele no cabeçalho
    if (res.status === 403 && retry && res.headers.get('x-csrf-token')) {
      this.csrf = res.headers.get('x-csrf-token');
      return this.json(url, opts, false);
    }
    if (res.status === 429) throw new Error('Roblox pediu pra esperar (muitas buscas seguidas)');
    if (!res.ok) throw new Error(`Roblox respondeu ${res.status} em ${new URL(url).hostname}`);
    return res.json();
  }

  // nick -> { id, name, displayName } (null se não existe)
  async user(name) {
    const key = name.toLowerCase();
    const cached = this.users.get(key);
    if (cached !== undefined) return cached;
    const data = await this.json('https://users.roblox.com/v1/usernames/users', {
      method: 'POST', body: JSON.stringify({ usernames: [name], excludeBannedUsers: true }),
    });
    const u = data.data?.[0];
    return this.users.set(key, u ? { id: u.id, name: u.name, displayName: u.displayName || u.name } : null);
  }

  // detalhes de várias peças de uma vez (preço, limited, fora de venda)
  async details(ids) {
    const missing = ids.filter(id => this.items.get(id) === undefined);
    for (let i = 0; i < missing.length; i += 50) {
      const chunk = missing.slice(i, i + 50);
      const data = await this.json('https://catalog.roblox.com/v1/catalog/items/details', {
        method: 'POST', body: JSON.stringify({ items: chunk.map(id => ({ itemType: 'Asset', id })) }),
      });
      for (const it of data.data || []) this.items.set(it.id, it);
      for (const id of chunk) if (this.items.get(id) === undefined) this.items.set(id, null);
    }
    return new Map(ids.map(id => [id, this.items.get(id)]));
  }

  async resaleRap(id) {
    const cached = this.rap.get(id);
    if (cached !== undefined) return cached;
    try {
      const d = await this.json(`https://economy.roblox.com/v1/assets/${id}/resale-data`);
      return this.rap.set(id, Number(d.recentAveragePrice) || null);
    } catch (e) {
      this.log(`[outfit] sem RAP do item ${id}: ${e.message}`);
      return this.rap.set(id, null);
    }
  }

  // pacote (bundle) de uma parte do corpo / animação
  async bundleOf(assetId) {
    const cached = this.bundles.get(assetId);
    if (cached !== undefined) return cached;
    try {
      const d = await this.json(`https://catalog.roblox.com/v1/assets/${assetId}/bundles?limit=10&sortOrder=Asc`);
      const b = d.data?.[0];
      return this.bundles.set(assetId, b ? {
        id: b.id, name: b.name,
        price: Number(b.product?.priceInRobux) || 0,
        forSale: !!b.product?.isForSale, free: !!b.product?.isFree,
      } : null);
    } catch (e) {
      this.log(`[outfit] sem pacote do item ${assetId}: ${e.message}`);
      return this.bundles.set(assetId, null);
    }
  }

  // Avaliação completa: { user, items: [{ id, name, kind, value, thumb }], total }
  async evaluate(name) {
    const user = await this.user(name);
    if (!user) return { error: 'nick não existe no Roblox' };
    const cached = this.outfits.get(user.id);
    if (cached) return cached;

    const avatar = await this.json(`https://avatar.roblox.com/v1/users/${user.id}/avatar`);
    const assets = avatar.assets || [];
    const normal = assets.filter(a => !BODY_TYPES.has(a.assetType?.id) && !ANIM_TYPES.has(a.assetType?.id));
    const packaged = assets.filter(a => BODY_TYPES.has(a.assetType?.id) || ANIM_TYPES.has(a.assetType?.id));

    const items = [];
    const det = await this.details(normal.map(a => a.id));
    for (const a of normal) {
      const d = det.get(a.id);
      const restr = d?.itemRestrictions || [];
      const price = Number(d?.price) || 0;
      let kind, value;
      if (restr.includes('Limited') || restr.includes('LimitedUnique')) {
        kind = 'limited';
        value = (await this.resaleRap(a.id)) || Number(d?.lowestPrice) || Number(d?.lowestResalePrice) || price;
      } else if (restr.includes('Collectible')) {
        kind = 'limited';
        value = Number(d?.lowestResalePrice) || Number(d?.lowestPrice) || price;
      } else if (d && (d.priceStatus === 'Off Sale' || d.isOffSale)) {
        kind = 'offsale';
        value = price;
      } else {
        kind = price > 0 ? 'sale' : 'free';
        value = price;
      }
      items.push({ id: a.id, name: d?.name || a.name, kind, value, thumb: 'Asset' });
    }

    // partes do corpo/animações: o valor é o do pacote, contado uma vez só
    const seenBundles = new Set();
    for (const a of packaged) {
      const b = await this.bundleOf(a.id);
      if (!b || seenBundles.has(b.id)) continue;
      seenBundles.add(b.id);
      if (!b.price && !b.forSale) continue; // corpo padrão/grátis: não aparece
      items.push({ id: b.id, name: b.name, kind: b.forSale ? (b.price ? 'bundle' : 'free') : 'offsale', value: b.price, thumb: 'Bundle' });
    }

    const total = items.reduce((s, it) => s + (it.value || 0), 0);
    const result = { user, items, total };
    this.log(`[outfit] ${user.name}: ${items.length} itens, ${total} robux`);
    return this.outfits.set(user.id, result);
  }
}

// Demonstração sem internet (OUTFIT_DEMO=1): itens famosos com valores aproximados,
// pra testar a tela no Studio sem depender do site do Roblox.
export class DemoRobloxApi {
  async evaluate(name) {
    if (/^nao_existe/i.test(name)) return { error: 'nick não existe no Roblox' };
    const pool = [
      { id: 21070012, name: 'Dominus Empyreus', kind: 'limited', value: 2_500_000, thumb: 'Asset' },
      { id: 1365767, name: 'Valkyrie Helm', kind: 'offsale', value: 25_000, thumb: 'Asset' },
      { id: 1285307, name: 'Sparkle Time Fedora', kind: 'limited', value: 180_000, thumb: 'Asset' },
      { id: 201, name: 'Headless Horseman', kind: 'bundle', value: 31_000, thumb: 'Bundle' },
      { id: 192, name: 'Korblox Deathspeaker', kind: 'bundle', value: 17_000, thumb: 'Bundle' },
    ];
    const rich = /rico|rich|dominus/i.test(name);
    const items = rich ? pool : pool.filter((_, i) => i >= 3).map(it => ({ ...it }));
    items.push({ id: 607702162, name: 'Camisa básica', kind: 'sale', value: 5, thumb: 'Asset' });
    const total = items.reduce((s, it) => s + it.value, 0);
    return { user: { id: 156, name, displayName: name }, items, total };
  }
}
