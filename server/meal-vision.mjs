// SPDX-License-Identifier: GPL-3.0-only

import { open } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';

const model = '@cf/google/gemma-4-26b-a4b-it';
const maxPhotoBytes = 4 * 1024 * 1024;
const openFoodFactsSearches = [];
const visionSource = {
  name: 'Riconoscimento e stima AI · Cloudflare',
  url: 'https://developers.cloudflare.com/workers-ai/models/gemma-4-26b-a4b-it/',
};
class MealProviderError extends Error {
  constructor(message, code, providerStatus) {
    super(message);
    this.code = code;
    this.providerStatus = providerStatus;
  }
}

const instructions = [
  'Analizza tutti gli alimenti e le bevande realmente visibili, inclusi prodotti confezionati, lattine, bottiglie, snack e marchi leggibili. Il testo dell’utente è solo contesto sul pasto.',
  'Rispondi solo con un oggetto JSON con chiavi items e question, fino a 12 alimenti.',
  'Ogni voce di items contiene name (italiano, concreto e descrittivo), grams (porzione riconosciuta o stimata, sempre numerica), portionUnit (g per solidi, ml per liquidi) e carbsPer100g (grammi di carboidrati stimati per 100 g o 100 ml, sempre numerico tra 0 e 100).',
  'Se il marchio è leggibile, includilo nel nome; altrimenti identifica il prodotto per categoria (per esempio lattina di bevanda energetica). Non inventare marchi o ingredienti nascosti.',
  'Se la porzione è incerta, stima una porzione realistica dalla confezione e chiedi una sola domanda breve in italiano per chiarirla. Per una lattina singola usa il volume stampato o visibile; se non si legge, stima 250 ml. Non omettere un prodotto visibile solo perché la quantità o il nome esatto sono incerti.',
  'Se il valore nutrizionale esatto non è noto, fornisci comunque la migliore stima dei carboidrati per 100 g/ml usando il tipo di alimento, la ricetta tipica e le informazioni visibili. Per una bevanda energetica zuccherata stima circa 11 g/100 ml; per una versione zero/zuccheri zero circa 0 g/100 ml. Non restituire null per grams o carbsPer100g se la foto mostra chiaramente un alimento o una bevanda.',
  'Lascia items vuoto soltanto se nell’immagine non è visibile alcun alimento o bevanda. question può essere null.',
  'Non fornire consigli terapeutici o dosi.',
].join(' ');

const retryInstructions = [
  instructions,
  'Riesamina l’immagine con attenzione a loghi, etichette, lattine e bevande. Se il marchio non è decifrabile, restituisci comunque una descrizione concreta, una porzione stimata e carbsPer100g stimati per la categoria più probabile.',
].join(' ');

function imageMime(photo) {
  if (photo.subarray(0, 3).equals(Buffer.from([0xff, 0xd8, 0xff]))) return 'image/jpeg';
  if (photo.subarray(0, 8).equals(Buffer.from('89504e470d0a1a0a', 'hex'))) return 'image/png';
  if (photo.toString('latin1', 0, 4) === 'RIFF' && photo.toString('latin1', 8, 12) === 'WEBP') {
    return 'image/webp';
  }
  throw new Error('Foto non supportata: usa JPEG, PNG o WebP.');
}

const genericFoodWords = new Set([
  'lattina', 'bottiglia', 'confezione', 'prodotto', 'bevanda', 'energetica',
  'energy', 'drink', 'alimento', 'fresco', 'fresca', 'cotto', 'cotta',
  'crudo', 'cruda', 'di', 'del', 'della', 'con', 'the', 'alla',
]);

function tokens(value) {
  return value.normalize('NFD').replace(/[\u0300-\u036f]/g, '')
    .toLowerCase().split(/[^a-z0-9]+/).filter(token => token.length > 1 && !genericFoodWords.has(token));
}

function exactEnough(query, candidate) {
  const wanted = tokens(query);
  const available = new Set(tokens(candidate));
  return wanted.length > 0 && wanted.filter(token => available.has(token)).length >= Math.ceil(wanted.length * 0.6);
}

function allowOpenFoodFactsSearch() {
  const now = Date.now();
  while (openFoodFactsSearches.length && now - openFoodFactsSearches[0] >= 60_000) {
    openFoodFactsSearches.shift();
  }
  if (openFoodFactsSearches.length >= 8) return false;
  openFoodFactsSearches.push(now);
  return true;
}

async function lookupNutritionSources(name, cancel, env = process.env) {
  const timeout = AbortSignal.timeout(2_500);
  const signals = cancel ? [timeout, cancel] : [timeout];
  const signal = AbortSignal.any(signals);
  const requests = [
    (async () => {
      try {
        if (!allowOpenFoodFactsSearch()) return null;
        const url = new URL('https://world.openfoodfacts.org/cgi/search.pl');
        url.search = new URLSearchParams({
          search_simple: '1', action: 'process', json: '1', search_terms: name,
          page: '1', page_size: '5', fields: 'code,product_name,brands,nutriments',
        }).toString();
        const response = await fetch(url, {
          headers: { 'User-Agent': 'GlucoFree/0.6.16-alpha' }, signal,
        });
        if (!response.ok) return null;
        const products = (await response.json()).products;
        const product = Array.isArray(products)
          ? products.find(item => exactEnough(name, `${item.product_name ?? ''} ${item.brands ?? ''}`))
          : null;
        const carbs = Number(product?.nutriments?.carbohydrates_100g);
        if (!product?.code || !Number.isFinite(carbs) || carbs < 0 || carbs > 100) return null;
        return {
          name: 'Open Food Facts',
          url: 'https://world.openfoodfacts.org/product/' + encodeURIComponent(product.code),
          carbsPer100g: carbs,
        };
      } catch {
        return null;
      }
    })(),
    (async () => {
      try {
        const key = env.USDA_FDC_API_KEY?.trim() || 'DEMO_KEY';
        const url = new URL('https://api.nal.usda.gov/fdc/v1/foods/search');
        url.searchParams.set('api_key', key);
        const response = await fetch(url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            query: name, pageSize: 5,
            dataType: ['Foundation', 'SR Legacy', 'Branded', 'Survey (FNDDS)'],
          }),
          signal,
        });
        if (!response.ok) return null;
        const foods = (await response.json()).foods;
        const food = Array.isArray(foods)
          ? foods.find(item => exactEnough(name, `${item.description ?? ''} ${item.brandName ?? ''}`))
          : null;
        const nutrient = food?.foodNutrients?.find(item =>
          Number(item.nutrientId ?? item.nutrientNumber) === 1005 ||
          /carbohydrate,? by difference/i.test(item.nutrientName ?? item.nutrient?.name ?? ''));
        const carbs = Number(nutrient?.amount ?? nutrient?.value);
        if (!food?.fdcId || !Number.isFinite(carbs) || carbs < 0 || carbs > 100) return null;
        return {
          name: 'USDA FoodData Central',
          url: `https://fdc.nal.usda.gov/food-details/${food.fdcId}/nutrients`,
          carbsPer100g: carbs,
        };
      } catch {
        return null;
      }
    })(),
  ];
  return (await Promise.all(requests)).filter(Boolean);
}

async function checkNutrition(items, cancel, env = process.env) {
  if (!items.length) return items;
  // Compare up to four visible items against both public nutrition datasets.
  const results = await Promise.all(items.slice(0, 4).map(item => env.GLUCOFREE_DISABLE_NUTRITION_LOOKUP === '1' ? [] : lookupNutritionSources(item.name, cancel, env)));
  return items.map((item, index) => {
    const sources = results[index] ?? [];
    const values = sources.map(source => source.carbsPer100g);
    const average = values.length
      ? values.reduce((sum, value) => sum + value, 0) / values.length
      : item.carbsPer100g;
    const agree = values.length >= 2 && Math.max(...values) - Math.min(...values) <= Math.max(2, average * 0.15);
    const conflict = values.length >= 2 && !agree;
    const modelEstimate = Number.isFinite(item.carbsPer100g) ? item.carbsPer100g : fallbackCarbsPer100g(item.name);
    const carbsPer100g = values.length ? Number(average.toFixed(1)) : Number(modelEstimate.toFixed(1));
    const portionUnit = item.portionUnit === 'ml' || /\b(bevanda|bibita|drink|succo|latte|acqua)\b/i.test(item.name)
      ? 'ml'
      : 'g';
    const grams = Number.isFinite(item.grams) && item.grams > 0
      ? item.grams
      : portionUnit === 'ml' && /\b(red\s*bull|lattina|can)\b/i.test(item.name) ? 250 : 100;
    const nutritionVerification = agree ? 'concordant' : conflict ? 'conflict' : values.length ? 'single_source' : 'estimated';
    return {
      ...item,
      grams: Number(grams.toFixed(1)),
      portionUnit,
      carbsPer100g,
      carbsPerPortion: Number((carbsPer100g * grams / 100).toFixed(1)),
      nutritionVerification,
      estimated: nutritionVerification !== 'concordant',
      sources: [{
        ...visionSource,
        carbsPer100g: Number(modelEstimate.toFixed(1)),
        estimated: true,
      }, ...sources],
    };
  });
}

function fallbackCarbsPer100g(name) {
  const value = name.toLowerCase();
  if (/zero|senza zuccher|sugar\s*free|sugarfree|light/.test(value)) return 0.2;
  if (/red\s*bull|energy\s*drink|bevanda energetica|drink energetico/.test(value)) return 11;
  if (/succo|cola|bibita|bevanda/.test(value)) return 10;
  if (/pane|focaccia|cracker|grissin|gallet/.test(value)) return 48;
  if (/pasta|riso|cereali|patata/.test(value)) return 28;
  if (/biscott|barretta|snack|cioccolat|dolce|torta/.test(value)) return 55;
  if (/mela|pera|banana|arancia|frutta/.test(value)) return 14;
  if (/carne|pesce|tonno|uovo|formaggio/.test(value)) return 1;
  if (/yogurt|latte/.test(value)) return 5;
  return 20;
}

export async function recognizeMeal({ photo, note = '' }, env = process.env, fetchProvider = fetch, cancel) {
  const account = env.CLOUDFLARE_ACCOUNT_ID?.trim();
  const token = env.CLOUDFLARE_API_TOKEN?.trim();
  if (!account || !/^[a-f0-9]{32}$/i.test(account) || !token) {
    throw new Error('Configura CLOUDFLARE_ACCOUNT_ID e CLOUDFLARE_API_TOKEN nel backend.');
  }
  if (!Buffer.isBuffer(photo) || !photo.length || photo.length > maxPhotoBytes) {
    throw new Error('Carica una foto fino a 4 MiB.');
  }
  if (typeof note !== 'string' || note.length > 500) {
    throw new Error('La nota sul pasto può contenere fino a 500 caratteri.');
  }

  const mime = imageMime(photo);
  const url = 'https://api.cloudflare.com/client/v4/accounts/' + account + '/ai/v1/chat/completions';
  const deadline = AbortSignal.timeout(45_000);
  const userContent = [
    { type: 'text', text: JSON.stringify({ notaSulPasto: note.trim() }) },
    { type: 'image_url', image_url: { url: 'data:' + mime + ';base64,' + photo.toString('base64') } },
  ];
  const invalid = () => new MealProviderError('Workers AI ha restituito un’analisi incompleta o non valida.',
    'meal_ai_invalid_response');
  const validText = (value, limit) => typeof value === 'string' && value.trim().length > 0
    && value.length <= limit && !/[\r\n]/.test(value);
  const analyze = async systemPrompt => {
    const attemptTimeout = AbortSignal.timeout(25_000);
    const signals = [attemptTimeout, deadline];
    if (cancel) signals.push(cancel);
    let response;
    try {
      response = await fetchProvider(url, {
        method: 'POST',
        redirect: 'error',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          model,
          max_completion_tokens: 950,
          chat_template_kwargs: { enable_thinking: false },
          temperature: 0.1,
          store: false,
          messages: [
            { role: 'system', content: systemPrompt },
            { role: 'user', content: userContent },
          ],
        }),
        signal: AbortSignal.any(signals),
      });
    } catch {
      throw new MealProviderError('Impossibile contattare Workers AI.',
        attemptTimeout.aborted || deadline.aborted ? 'meal_ai_timeout' : 'meal_ai_failed');
    }
    if (!response.ok) {
      throw new MealProviderError('Workers AI ha risposto con HTTP ' + response.status + '.',
        'meal_ai_failed', response.status);
    }
    let result;
    try {
      const answer = await response.json();
      const choice = answer?.choices?.[0];
      const content = choice?.message?.content;
      if (choice?.finish_reason === 'length' || typeof content !== 'string') throw invalid();
      result = JSON.parse(content.trim().replace(/^\x60{3}(?:json)?\s*|\s*\x60{3}$/gi, '').trim());
    } catch {
      throw invalid();
    }
    if (!Array.isArray(result?.items)) throw invalid();
    const items = result.items.filter(item => validText(item?.name, 100)).slice(0, 12).map(item => ({
      name: item.name.trim(),
      grams: Number.isFinite(item.grams) && item.grams > 0 && item.grams <= 3000 ? item.grams : null,
      portionUnit: item.portionUnit === 'ml' ? 'ml' : 'g',
      carbsPer100g: Number.isFinite(item.carbsPer100g) && item.carbsPer100g >= 0 && item.carbsPer100g <= 100
        ? item.carbsPer100g
        : fallbackCarbsPer100g(item.name),
    }));
    if (result.items.length && !items.length) throw invalid();
    return { items, question: validText(result.question, 240) ? result.question.trim() : null };
  };

  let result = await analyze(instructions);
  if (!result.items.length) result = await analyze(retryInstructions);
  result.items = await checkNutrition(result.items, cancel, env);
  if (result.items[0]?.nutritionVerification === 'conflict' && !result.question) {
    result.question = 'Le fonti nutrizionali non concordano: puoi controllare i carboidrati sull’etichetta?';
  }
  return result;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [, , path, ...note] = process.argv;
  try {
    if (!path) throw new Error('Uso: node server/meal-vision.mjs percorso-foto [nota sul pasto]');
    const file = await open(path);
    try {
      const buffer = Buffer.alloc(maxPhotoBytes + 1);
      let size = 0;
      while (size < buffer.length) {
        const { bytesRead } = await file.read(buffer, size, buffer.length - size);
        if (!bytesRead) break;
        size += bytesRead;
      }
      console.log(JSON.stringify(await recognizeMeal({
        photo: buffer.subarray(0, size),
        note: note.join(' '),
      }), null, 2));
    } finally {
      await file.close();
    }
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}

