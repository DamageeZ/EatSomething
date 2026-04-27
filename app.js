const API_ROOT = "https://tum-dev.github.io/eat-api";
const API_LANGUAGE = "en";
const CACHE_KEY = "eat-something-settings";
const TRANSLATION_CACHE_KEY = "eat-something-translations-v2";
const TRANSLATION_API_ROOT = "https://api.mymemory.translated.net/get";
const allowedCanteenIds = new Set([
  "mensa-garching",
  "mensa-leopoldstr",
  "mensa-arcisstr"
]);
const compareCanteenIds = ["mensa-arcisstr", "mensa-leopoldstr"];
const weekMenuCache = new Map();
let activeLoadId = 0;

const localDishTranslations = new Map([
  ["pizza funghi", "蘑菇披萨"],
  ["cevapcici (5 pieces) with ajvar", "巴尔干烤肉肠（5个）配阿伊瓦尔辣椒酱"]
]);

const toppingTranslations = new Map([
  ["funghi", "蘑菇"],
  ["pollo", "鸡肉"],
  ["margherita", "玛格丽特"],
  ["salami", "萨拉米"],
  ["tonno", "金枪鱼"],
  ["vegetaria", "蔬菜"],
  ["verdure", "蔬菜"]
]);

const fallbackCanteens = [
  { name: "Mensa Garching", canteen_id: "mensa-garching", open_hours: { mon: { start: "10:45", end: "14:15" }, tue: { start: "10:45", end: "14:15" }, wed: { start: "10:45", end: "14:15" }, thu: { start: "10:45", end: "14:15" }, fri: { start: "10:45", end: "14:15" } } },
  { name: "Mensa Leopoldstrasse", canteen_id: "mensa-leopoldstr", open_hours: { mon: { start: "11:00", end: "14:30" }, tue: { start: "11:00", end: "14:30" }, wed: { start: "11:00", end: "14:30" }, thu: { start: "11:00", end: "14:30" }, fri: { start: "11:00", end: "14:00" } } },
  { name: "Mensa Arcisstrasse", canteen_id: "mensa-arcisstr", open_hours: { mon: { start: "11:00", end: "14:00" }, tue: { start: "11:00", end: "14:00" }, wed: { start: "11:00", end: "14:00" }, thu: { start: "11:00", end: "14:00" }, fri: { start: "11:00", end: "14:00" } } }
];

const state = {
  canteens: fallbackCanteens,
  selectedCanteen: "mensa-garching",
  filter: "all",
  dishes: [],
  comparisonDishes: new Map(),
  isMenuLoading: false,
  isCompareLoading: false,
  date: new Date(),
  translations: new Map()
};

const nodes = {
  canteenSelect: document.querySelector("#canteenSelect"),
  dishList: document.querySelector("#dishList"),
  dishTemplate: document.querySelector("#dishTemplate"),
  compareGrid: document.querySelector("#compareGrid"),
  compareStatus: document.querySelector("#compareStatus"),
  statusText: document.querySelector("#statusText"),
  openHours: document.querySelector("#openHours"),
  pickName: document.querySelector("#pickName"),
  pickMeta: document.querySelector("#pickMeta"),
  pickButton: document.querySelector("#pickButton"),
  refreshButton: document.querySelector("#refreshButton"),
  prevDateButton: document.querySelector("#prevDateButton"),
  nextDateButton: document.querySelector("#nextDateButton"),
  pageTitle: document.querySelector("#pageTitle"),
  todayLabel: document.querySelector("#todayLabel"),
  segments: [...document.querySelectorAll(".segment")]
};

init();

async function init() {
  loadSettings();
  loadTranslations();
  renderDate();
  bindEvents();
  renderCanteens();

  if ("serviceWorker" in navigator) {
    navigator.serviceWorker.register("./service-worker.js");
  }

  await loadCanteens();
  loadMenu();
}

function bindEvents() {
  nodes.canteenSelect.addEventListener("change", () => {
    state.selectedCanteen = nodes.canteenSelect.value;
    saveSettings();
    loadMenu();
  });

  nodes.segments.forEach((button) => {
    button.addEventListener("click", () => {
      state.filter = button.dataset.filter;
      saveSettings();
      renderFilter();
      renderDishes();
      renderComparison();
      pickDish();
    });
  });

  nodes.pickButton.addEventListener("click", pickDish);
  nodes.refreshButton.addEventListener("click", () => loadMenu({ forceRefresh: true }));
  nodes.prevDateButton.addEventListener("click", () => changeDate(-1));
  nodes.nextDateButton.addEventListener("click", () => changeDate(1));
}

function loadSettings() {
  try {
    const saved = JSON.parse(localStorage.getItem(CACHE_KEY) || "{}");
    state.selectedCanteen = saved.selectedCanteen || state.selectedCanteen;
    state.filter = saved.filter || state.filter;
  } catch {
    saveSettings();
  }
}

function saveSettings() {
  localStorage.setItem(CACHE_KEY, JSON.stringify({
    selectedCanteen: state.selectedCanteen,
    filter: state.filter
  }));
}

async function loadCanteens() {
  try {
    const response = await fetch(`${API_ROOT}/enums/canteens.json`);
    if (!response.ok) throw new Error(`canteens ${response.status}`);
    const canteens = await response.json();
    state.canteens = canteens.filter((canteen) => allowedCanteenIds.has(canteen.canteen_id));
    renderCanteens();
  } catch {
    setStatus("使用内置食堂列表");
  }
}

async function loadMenu(options = {}) {
  const loadId = ++activeLoadId;
  const date = new Date(state.date);
  const forceRefresh = options.forceRefresh === true;

  state.isMenuLoading = true;
  state.isCompareLoading = true;
  state.dishes = [];
  state.comparisonDishes = new Map();
  setStatus("读取菜单");
  nodes.compareStatus.textContent = "读取中";
  nodes.refreshButton.disabled = true;
  renderDate();
  renderOpenHours();
  renderDishes();
  renderComparison();
  pickDish();

  try {
    const [selectedDishes, comparisonResults] = await Promise.all([
      fetchDailyDishes(state.selectedCanteen, date, { forceRefresh }),
      fetchComparisonDishes(date, { forceRefresh })
    ]);
    if (loadId !== activeLoadId) return;

    state.dishes = selectedDishes;
    state.comparisonDishes = new Map(comparisonResults);
    state.isMenuLoading = false;
    state.isCompareLoading = false;
    setStatus(state.dishes.length ? `${state.dishes.length} 道菜` : "没有菜单");
    renderDishes();
    renderComparison();
    pickDish();
    translateMenusInBackground(loadId, [state.dishes, ...state.comparisonDishes.values()]);
  } catch {
    if (loadId !== activeLoadId) return;
    state.dishes = [];
    state.comparisonDishes = new Map();
    state.isMenuLoading = false;
    state.isCompareLoading = false;
    setStatus("菜单读取失败");
    renderDishes();
    renderComparison();
    pickDish();
  } finally {
    if (loadId === activeLoadId) {
      nodes.refreshButton.disabled = false;
    }
  }
}

function changeDate(direction) {
  state.date = addBusinessDays(state.date, direction);
  loadMenu();
}

async function fetchDailyDishes(canteenId, date, options = {}) {
  const menu = await fetchWeekMenu(canteenId, date, options);
  const dateKey = toDateKey(date);
  const today = menu.days.find((day) => day.date === dateKey);
  return today?.dishes || [];
}

async function fetchWeekMenu(canteenId, date, options = {}) {
  const { year, week } = getISOWeek(date);
  const cacheKey = `${API_LANGUAGE}:${canteenId}:${year}:${week}`;

  if (options.forceRefresh) {
    weekMenuCache.delete(cacheKey);
  }

  if (!weekMenuCache.has(cacheKey)) {
    const url = `${API_ROOT}/${API_LANGUAGE}/${canteenId}/${year}/${week}.json`;
    const request = fetch(url, { cache: options.forceRefresh ? "reload" : "default" }).then((response) => {
      if (!response.ok) throw new Error(`menu ${response.status}`);
      return response.json();
    }).catch((error) => {
      weekMenuCache.delete(cacheKey);
      throw error;
    });
    weekMenuCache.set(cacheKey, request);
  }

  return weekMenuCache.get(cacheKey);
}

async function fetchComparisonDishes(date, options = {}) {
  return Promise.all(compareCanteenIds.map(async (canteenId) => {
    try {
      const dishes = await fetchDailyDishes(canteenId, date, options);
      return [canteenId, dishes];
    } catch {
      return [canteenId, []];
    }
  }));
}

async function translateMenusInBackground(loadId, dishLists) {
  const uniqueDishes = uniqueByName(dishLists.flat());
  if (!uniqueDishes.length) return;

  await translateDishes(uniqueDishes, { updateStatus: false });
  if (loadId !== activeLoadId) return;

  renderDishes();
  renderComparison();
  pickDish();
  setStatus(state.dishes.length ? `${state.dishes.length} 道菜，已翻译` : "没有菜单");
}

function renderDate() {
  nodes.pageTitle.textContent = `${dateTitlePrefix(state.date)}吃什么`;
  nodes.todayLabel.textContent = new Intl.DateTimeFormat("zh-CN", {
    weekday: "long",
    month: "long",
    day: "numeric"
  }).format(state.date);
}

function renderCanteens() {
  nodes.canteenSelect.replaceChildren(...state.canteens.map((canteen) => {
    const option = document.createElement("option");
    option.value = canteen.canteen_id;
    option.textContent = canteen.name;
    option.selected = canteen.canteen_id === state.selectedCanteen;
    return option;
  }));

  if (!state.canteens.some((canteen) => canteen.canteen_id === state.selectedCanteen)) {
    state.selectedCanteen = state.canteens[0]?.canteen_id || "mensa-garching";
    saveSettings();
  }

  renderFilter();
  renderOpenHours();
}

function renderFilter() {
  nodes.segments.forEach((button) => {
    button.classList.toggle("active", button.dataset.filter === state.filter);
  });
}

function renderOpenHours() {
  const canteen = selectedCanteen();
  const day = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"][state.date.getDay()];
  const hours = canteen?.open_hours?.[day];
  nodes.openHours.textContent = hours ? `${hours.start}-${hours.end}` : "今日可能不营业";
}

function renderDishes() {
  const dishes = filteredDishes();
  nodes.dishList.replaceChildren();

  if (!dishes.length) {
    const empty = document.createElement("p");
    empty.className = "empty";
    empty.textContent = state.isMenuLoading
      ? "正在读取菜单"
      : state.dishes.length ? "当前筛选下没有菜品" : "没有找到菜单";
    nodes.dishList.append(empty);
    return;
  }

  for (const dish of dishes) {
    nodes.dishList.append(createDishCard(dish));
  }
}

function renderComparison() {
  nodes.compareGrid.replaceChildren(...compareCanteenIds.map((canteenId) => {
    const column = document.createElement("section");
    column.className = "compare-column";
    column.setAttribute("aria-label", compareCanteenName(canteenId));

    const dishes = filteredDishList(state.comparisonDishes.get(canteenId) || []);
    const header = document.createElement("div");
    header.className = "compare-column-header";
    header.innerHTML = `<strong>${compareCanteenName(canteenId)}</strong><span>${dishes.length} 道</span>`;

    const list = document.createElement("div");
    list.className = "compare-list";

    if (!dishes.length) {
      const empty = document.createElement("p");
      empty.className = "empty";
      empty.textContent = state.isCompareLoading ? "读取中" : "没有匹配菜品";
      list.append(empty);
    } else {
      list.append(...dishes.map((dish) => createDishCard(dish, { compact: true })));
    }

    column.append(header, list);
    return column;
  }));

  const total = [...state.comparisonDishes.values()].reduce((sum, dishes) => sum + filteredDishList(dishes).length, 0);
  if (state.comparisonDishes.size) {
    nodes.compareStatus.textContent = total ? `${total} 道可选` : "暂无匹配";
  }
}

function createDishCard(dish, options = {}) {
  const card = nodes.dishTemplate.content.firstElementChild.cloneNode(true);
  if (options.compact) card.classList.add("compact");

  const translatedName = displayDishName(dish);
  card.querySelector(".dish-type").textContent = translateDishType(dish.dish_type);
  card.querySelector("h3").textContent = translatedName;
  card.querySelector(".original-name").textContent = translatedName === dish.name ? "" : dish.name;
  card.querySelector(".price").textContent = formatPrice(dish.prices?.students);

  const badges = card.querySelector(".badges");
  badges.replaceChildren(...visibleLabels(dish).map((label) => {
    const badge = document.createElement("span");
    badge.className = `badge ${label.toLowerCase()}`;
    badge.textContent = translateLabel(label);
    return badge;
  }));

  return card;
}

function pickDish() {
  const dishes = filteredDishes();
  if (!dishes.length) {
    nodes.pickName.textContent = state.isMenuLoading ? "正在读取菜单" : "暂无可推荐菜品";
    nodes.pickMeta.textContent = state.isMenuLoading ? "稍等一下" : "换个食堂或筛选试试";
    return;
  }

  const dish = dishes[Math.floor(Math.random() * dishes.length)];
  nodes.pickName.textContent = displayDishName(dish);
  nodes.pickMeta.textContent = `${translateDishType(dish.dish_type)} · ${formatPrice(dish.prices?.students)}`;
}

function filteredDishes() {
  return filteredDishList(state.dishes);
}

function filteredDishList(dishes) {
  return dishes.filter((dish) => {
    const labels = dish.labels || [];
    if (state.filter === "vegan") return labels.includes("VEGAN");
    if (state.filter === "vegetarian") return labels.includes("VEGETARIAN") || labels.includes("VEGAN");
    return true;
  });
}

function selectedCanteen() {
  return state.canteens.find((canteen) => canteen.canteen_id === state.selectedCanteen);
}

function uniqueByName(dishes) {
  const seen = new Set();
  return dishes.filter((dish) => {
    const key = normalizeText(dish.name);
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

function compareCanteenName(canteenId) {
  return {
    "mensa-arcisstr": "Arcis",
    "mensa-leopoldstr": "Leopold"
  }[canteenId] || selectedCanteen()?.name || canteenId;
}

function visibleLabels(dish) {
  const priority = ["VEGAN", "VEGETARIAN", "MEAT", "PORK", "BEEF", "FISH", "LACTOSE", "GLUTEN"];
  return priority.filter((label) => dish.labels?.includes(label)).slice(0, 4);
}

function translateLabel(label) {
  return {
    VEGAN: "纯素",
    VEGETARIAN: "素食",
    MEAT: "肉",
    PORK: "猪肉",
    BEEF: "牛肉",
    FISH: "鱼",
    LACTOSE: "乳糖",
    GLUTEN: "麸质"
  }[label] || label;
}

function translateDishType(type) {
  return {
    Pasta: "意面",
    Pizza: "披萨",
    Grill: "烧烤",
    Wok: "炒菜",
    Studitopf: "学生锅",
    "Vegetarisch/fleischlos": "素食",
    Vegan: "纯素",
    Fleisch: "肉类",
    Fisch: "鱼类",
    "Tagessupe, Brot, Obst": "每日汤品",
    "Tagessuppe, Brot, Obst": "每日汤品",
    "Dessert (Glas)": "甜点"
  }[type] || type || "菜单";
}

function displayDishName(dish) {
  return dish.translatedName || state.translations.get(normalizeText(dish.name)) || dish.name;
}

function loadTranslations() {
  try {
    const saved = JSON.parse(localStorage.getItem(TRANSLATION_CACHE_KEY) || "{}");
    state.translations = new Map(Object.entries(saved));
  } catch {
    state.translations = new Map();
  }
}

function saveTranslations() {
  localStorage.setItem(
    TRANSLATION_CACHE_KEY,
    JSON.stringify(Object.fromEntries(state.translations.entries()))
  );
}

async function translateDishes(dishes, options = {}) {
  const updateStatus = options.updateStatus !== false;
  if (updateStatus) setStatus(`翻译 ${dishes.length} 道菜`);
  let translatedCount = 0;

  for (const dish of dishes) {
    const key = normalizeText(dish.name);
    const cached = state.translations.get(key);
    if (cached) {
      dish.translatedName = cached;
      translatedCount += 1;
      continue;
    }

    const translated = localTranslateDishName(dish.name) || await translateText(dish.name);
    if (translated) {
      dish.translatedName = translated;
      state.translations.set(key, translated);
      translatedCount += 1;
      saveTranslations();
    }
  }

  if (updateStatus) {
    setStatus(translatedCount === dishes.length ? `${dishes.length} 道菜，已翻译` : `${dishes.length} 道菜，部分已翻译`);
  }
}

async function translateText(text) {
  const url = new URL(TRANSLATION_API_ROOT);
  url.searchParams.set("q", text);
  url.searchParams.set("langpair", "en|zh-CN");

  try {
    const response = await fetch(url);
    if (!response.ok) return "";
    const payload = await response.json();
    const translated = cleanTranslation(payload.responseData?.translatedText || "");
    return needsBetterTranslation(text, translated) ? "" : polishDishTranslation(translated);
  } catch {
    return "";
  }
}

function localTranslateDishName(text) {
  const normalized = normalizeForLookup(text);
  const exact = localDishTranslations.get(normalized);
  if (exact) return exact;

  const pizzaMatch = normalized.match(/^pizza\s+(.+)$/);
  if (pizzaMatch) {
    const topping = toppingTranslations.get(pizzaMatch[1]);
    if (topping) return `${topping}披萨`;
  }

  const cevapciciMatch = normalized.match(/^cevapcici\s*\((\d+)\s*pieces?\)\s*with\s*ajvar$/);
  if (cevapciciMatch) {
    return `巴尔干烤肉肠（${cevapciciMatch[1]}个）配阿伊瓦尔辣椒酱`;
  }

  return "";
}

function polishDishTranslation(text) {
  return text
    .replaceAll("ajvar", "阿伊瓦尔辣椒酱")
    .replaceAll("Ajvar", "阿伊瓦尔辣椒酱")
    .replaceAll("Cevapcici", "巴尔干烤肉肠")
    .replaceAll("Köfte", "土耳其肉丸")
    .replaceAll("Halloumi", "哈罗米奶酪")
    .replaceAll("Polenta", "玉米粥")
    .replaceAll("Bolognese", "博洛尼亚肉酱")
    .replaceAll("Funghi", "蘑菇")
    .replaceAll("Pizza", "披萨")
    .replace(/\s+（/g, "（")
    .replace(/）\s+/g, "）")
    .trim();
}

function needsBetterTranslation(source, translated) {
  if (!translated) return true;
  if (normalizeForLookup(source) === normalizeForLookup(translated)) return true;

  const sourceWords = source.match(/[A-Za-z][A-Za-z-]*/g) || [];
  if (!sourceWords.length) return false;

  const translatedWords = translated.match(/[A-Za-z][A-Za-z-]*/g) || [];
  return translatedWords.length / sourceWords.length > 0.45;
}

function cleanTranslation(text) {
  const parser = new DOMParser();
  return parser.parseFromString(text, "text/html").documentElement.textContent.trim();
}

function normalizeText(text) {
  return `${API_LANGUAGE}:${text.trim().replace(/\s+/g, " ")}`;
}

function normalizeForLookup(text) {
  return text
    .trim()
    .toLowerCase()
    .replace(/\s+/g, " ");
}

function formatPrice(price) {
  if (!price) return "学生价未知";
  const base = Number(price.base_price || 0);
  const unit = Number(price.price_per_unit || 0);
  const pieces = [];
  if (base > 0) pieces.push(`${base.toFixed(2)} EUR`);
  if (unit > 0) pieces.push(`${unit.toFixed(2)} EUR/${price.unit || "100g"}`);
  return pieces.length ? `学生 ${pieces.join(" + ")}` : "学生价按称重";
}

function setStatus(message) {
  nodes.statusText.textContent = message;
}

function dateTitlePrefix(date) {
  const dayDelta = calendarDayDelta(startOfDay(new Date()), startOfDay(date));
  if (dayDelta === -1) return "昨天";
  if (dayDelta === 0) return "今天";
  if (dayDelta === 1) return "明天";
  if (dayDelta === 2) return "后天";

  return new Intl.DateTimeFormat("zh-CN", {
    month: "numeric",
    day: "numeric"
  }).format(date);
}

function addBusinessDays(date, direction) {
  const next = new Date(date);

  do {
    next.setDate(next.getDate() + direction);
  } while (isWeekend(next));

  return next;
}

function isWeekend(date) {
  return date.getDay() === 0 || date.getDay() === 6;
}

function startOfDay(date) {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate());
}

function calendarDayDelta(fromDate, toDate) {
  return Math.round((toDate - fromDate) / 86400000);
}

function toDateKey(date) {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, "0");
  const day = String(date.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

function getISOWeek(date) {
  const target = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()));
  const dayNumber = target.getUTCDay() || 7;
  target.setUTCDate(target.getUTCDate() + 4 - dayNumber);
  const yearStart = new Date(Date.UTC(target.getUTCFullYear(), 0, 1));
  const week = Math.ceil((((target - yearStart) / 86400000) + 1) / 7);
  return { year: target.getUTCFullYear(), week };
}
