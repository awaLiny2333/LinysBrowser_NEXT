import { webview } from "@kit.ArkWeb";
import lazy { deviceInfo } from "@kit.BasicServicesKit";
import lazy { meow, meowLevel } from "../../../../catstypicalframework/utils/catsLogger";
import lazy { getCurrentAppUserAgent, userAgentClientHintsStrategy } from "../settings";

let metadataLogged = false;

const UACH_STRATEGY_AUTO = 'auto';
const UACH_STRATEGY_OFF = 'off';

// Linux UA strings do not carry a kernel version, and ArkWeb treats an empty platformVersion as
// "use its default" (the OpenHarmony version), so use a plausible fixed Linux kernel version.
const CHROMIUM_SPOOF_LINUX_PLATFORM_VERSION = '6.8.0';

interface ExtraUaBrand {
  brand: string;
  version: string;
  fullVersion: string;
}

interface ChromiumSpoofProfile {
  platform: string;
  platformVersion: string;
  architecture: string;
  bitness: string;
  wow64: boolean;
  mobile: boolean;
  formFactors: Array<webview.UserAgentFormFactor>;
  model: string;
  primaryBrand: string;
  primaryBrandVersion: string;
  primaryUaFullVersion: string;
  chromiumUaFullVersion: string;
  includeArkWeb: boolean;
  extraBrands: Array<ExtraUaBrand>;
}

/**
 * Apply user agent from settings.
 */
export function applyUserAgentFromSettings() {
  // NOTE: do not enable UA-CH here. This runs before the ArkWeb engine is initialized,
  // and enabling the static switch too early is ineffective. The per-controller path
  // (onControllerAttached -> applyUserAgentClientHints) calls it once the engine is ready.
  const ua = getCurrentAppUserAgent();
  meow(`User agent: [${ua}]`, 'applyUserAgentFromSettings', meowLevel.INFO);
  webview.WebviewController.setAppCustomUserAgent(ua);
}

/**
 * Synchronize the process-wide UA-CH switch with the selected strategy.
 *
 * This is a static, process-wide switch. It must be called only after the ArkWeb engine is
 * initialized (controller attach or a settings change), and it applies to every controller.
 */
function syncUserAgentClientHintsEnabled(enabled: boolean): void {
  try {
    if (webview.WebviewController.getUserAgentClientHintsEnabled() != enabled) {
      webview.WebviewController.setUserAgentClientHintsEnabled(enabled);
      meow(enabled ? 'User-Agent Client Hints enabled.' : 'User-Agent Client Hints disabled.',
        'syncUserAgentClientHintsEnabled', meowLevel.INFO);
    }
  } catch (e) {
    meow(`Failed to ${enabled ? 'enable' : 'disable'} User-Agent Client Hints: ${e}`,
      'syncUserAgentClientHintsEnabled', meowLevel.ERROR);
  }
}

/**
 * Apply the selected UA-CH strategy immediately. The settings UI calls this on change.
 */
export function applyUserAgentClientHintsStrategy(): void {
  const strategy = userAgentClientHintsStrategy();
  syncUserAgentClientHintsEnabled(strategy != UACH_STRATEGY_OFF);
}

/**
 * The first ABI in deviceInfo.abiList is the one the process prefers.
 * Examples: "arm64-v8a", "arm64-v8a,armeabi-v7a", "x86_64".
 */
function primaryAbi(): string {
  try {
    const list = deviceInfo.abiList;
    if (!list) {
      return '';
    }
    const comma = list.indexOf(',');
    const abi = comma >= 0 ? list.substring(0, comma) : list;
    return abi.trim();
  } catch (e) {
    return '';
  }
}

/**
 * Map an OHOS ABI to the value used by Sec-CH-UA-Arch.
 * See also: https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Sec-CH-UA-Arch
 */
function architectureOfAbi(abi: string): string {
  if (!abi) {
    return '';
  }
  if (abi.startsWith('arm') || abi.startsWith('aarch')) {
    return 'arm';
  }
  if (abi.startsWith('x86')) {
    return 'x86';
  }
  if (abi.startsWith('mips')) {
    return 'mips';
  }
  if (abi.startsWith('ppc')) {
    return 'ppc';
  }
  if (abi.startsWith('s390')) {
    return 's390';
  }
  if (abi.startsWith('sparc')) {
    return 'sparc';
  }
  if (abi.startsWith('riscv')) {
    return 'riscv';
  }
  return '';
}

function bitnessOfAbi(abi: string): string {
  if (!abi) {
    return '';
  }
  return abi.includes('64') ? '64' : '32';
}

function fullVersionOfBrand(brands: Array<webview.UserAgentBrandVersion>, brandName: string): string {
  for (let i = 0; i < brands.length; i++) {
    if (brands[i].getBrand() == brandName) {
      return brands[i].getFullVersion();
    }
  }
  return '';
}

function brandsToString(brands: Array<webview.UserAgentBrandVersion>): string {
  let result = '';
  for (let i = 0; i < brands.length; i++) {
    if (i > 0) {
      result += ', ';
    }
    result += `${brands[i].getBrand()}/${brands[i].getMajorVersion()}/${brands[i].getFullVersion()}`;
  }
  return result;
}

function majorVersionOf(version: string): string {
  if (!version) {
    return '';
  }
  const dot = version.indexOf('.');
  return dot >= 0 ? version.substring(0, dot) : version;
}

function normalizeVersion(version: string, segments: number): string {
  if (!version) {
    return '';
  }
  const parts = version.trim().split('.');
  let result = '';
  for (let i = 0; i < segments; i++) {
    if (i > 0) {
      result += '.';
    }
    result += i < parts.length ? parts[i] : '0';
  }
  return result;
}

function normalizeFullVersion(version: string): string {
  return normalizeVersion(version, 4);
}

function normalizePlatformVersion(version: string): string {
  return normalizeVersion(version, 3);
}

function createBrandWithVersion(brand: string, version: string, fullVersion: string): webview.UserAgentBrandVersion {
  const result = new webview.UserAgentBrandVersion();
  result.setBrand(brand);
  result.setMajorVersion(version);
  result.setFullVersion(fullVersion);
  return result;
}

function createBrand(brand: string, fullVersion: string): webview.UserAgentBrandVersion {
  return createBrandWithVersion(brand, majorVersionOf(fullVersion), fullVersion);
}

function copyBrand(brand: webview.UserAgentBrandVersion): webview.UserAgentBrandVersion {
  const result = new webview.UserAgentBrandVersion();
  result.setBrand(brand.getBrand());
  result.setMajorVersion(brand.getMajorVersion());
  result.setFullVersion(brand.getFullVersion());
  return result;
}

function findBrand(brands: Array<webview.UserAgentBrandVersion>, brandName: string): webview.UserAgentBrandVersion | undefined {
  for (let i = 0; i < brands.length; i++) {
    if (brands[i].getBrand() == brandName) {
      return copyBrand(brands[i]);
    }
  }
  return undefined;
}

/**
 * Copy a metadata object so that the defaults returned by the framework are never mutated in place.
 * Empty values in a UserAgentMetadata mean "use the ArkWeb default", so every field we know is copied explicitly.
 */
function copyMetadata(source: webview.UserAgentMetadata): webview.UserAgentMetadata {
  const result = new webview.UserAgentMetadata();

  const sourceBrands = source.getBrandVersionList();
  const brands: Array<webview.UserAgentBrandVersion> = [];
  for (let i = 0; i < sourceBrands.length; i++) {
    brands.push(copyBrand(sourceBrands[i]));
  }
  result.setBrandVersionList(brands);
  result.setArchitecture(source.getArchitecture());
  result.setBitness(source.getBitness());
  result.setFormFactors(source.getFormFactors().slice());
  result.setFullVersion(source.getFullVersion());
  result.setMobile(source.getMobile());
  result.setModel(source.getModel());
  result.setPlatform(source.getPlatform());
  result.setPlatformVersion(source.getPlatformVersion());
  result.setWow64(source.getWow64());

  return result;
}

/**
 * Derive a UA-CH profile from the effective UA.
 *
 * Chrome, Edge, Opera, Opera GX, Samsung Browser, Yandex Browser and Vivaldi are adapted when their
 * UA has the corresponding token; Android WebView is adapted from its wv token plus Chrome version. OpenHarmony is adapted as the platform: the default OpenHarmony
 * UA uses Chromium+ArkWeb brands, while a HuaweiBrowser UA uses Chromium+HuaweiBrowser brands.
 * Firefox and UAs without a recognized token keep the truthful HarmonyOS metadata. Chrome-lookalike
 * browsers without a unique UA token (Brave, Arc, etc.) are treated as Google Chrome.
 *
 * UA strings are reduced, so fields not represented in the UA use conservative defaults: Linux has
 * no kernel version in the UA, Windows uses the NT version, and Android/macOS use the version in
 * the UA.
 */
function deriveChromiumProfile(ua: string): ChromiumSpoofProfile | undefined {
  if (/Firefox\/|FxiOS\//i.test(ua) || /SMART-TV|Tizen/i.test(ua)) {
    return undefined;
  }

  const openHarmony = /OpenHarmony/i.test(ua);
  const androidWebView = /;\s*wv\)/i.test(ua);
  const huawei = /HuaweiBrowser\/([\d.]+)/i.exec(ua);
  const edge = /EdgA?\/([\d.]+)/i.exec(ua);
  const operaGx = /OPRGX\/([\d.]+)/i.exec(ua);
  const opera = /OPR\/([\d.]+)/i.exec(ua);
  const samsung = /SamsungBrowser\/([\d.]+)/i.exec(ua);
  let yandex = /YaBrowser\/([\d.]+)/i.exec(ua);
  if (!yandex) {
    yandex = /Yandex\/([\d.]+)/i.exec(ua);
  }
  const vivaldi = /Vivaldi\/([\d.]+)/i.exec(ua);
  const chrome = /Chrome\/([\d.]+)/i.exec(ua);
  if (!edge && !operaGx && !opera && !samsung && !yandex && !vivaldi && !huawei && !chrome) {
    return undefined;
  }

  let primaryBrand = '';
  let primaryBrandVersion = '';
  let primaryUaFullVersion = '';
  const extraBrands: Array<ExtraUaBrand> = [];
  if (edge) {
    primaryBrand = 'Microsoft Edge';
    primaryUaFullVersion = normalizeFullVersion(edge[1]);
    primaryBrandVersion = majorVersionOf(primaryUaFullVersion);
  } else if (operaGx) {
    primaryBrand = 'Opera GX';
    primaryUaFullVersion = normalizeFullVersion(operaGx[1]);
    primaryBrandVersion = majorVersionOf(primaryUaFullVersion);
  } else if (opera) {
    primaryBrand = 'Opera';
    primaryUaFullVersion = normalizeFullVersion(opera[1]);
    primaryBrandVersion = majorVersionOf(primaryUaFullVersion);
  } else if (samsung) {
    primaryUaFullVersion = normalizeFullVersion(samsung[1]);
    primaryBrandVersion = normalizeVersion(samsung[1], 2);
    const samsungMajor = parseInt(majorVersionOf(primaryUaFullVersion), 10);
    // Samsung rebranded Samsung Internet to Samsung Browser around Windows 30 / Android 31.
    const samsungCurrent = /Windows NT/i.test(ua) ? samsungMajor >= 30 : samsungMajor >= 31;
    primaryBrand = samsungCurrent ? 'Samsung Browser' : 'Samsung Internet';
  } else if (yandex) {
    primaryBrand = 'YaBrowser';
    primaryUaFullVersion = normalizeFullVersion(yandex[1]);
    primaryBrandVersion = normalizeVersion(yandex[1], 2);
    const yandexBrand: ExtraUaBrand = {
      brand: 'Yandex',
      version: primaryBrandVersion,
      fullVersion: primaryUaFullVersion
    };
    extraBrands.push(yandexBrand);
  } else if (vivaldi) {
    primaryBrand = 'Vivaldi';
    primaryUaFullVersion = normalizeFullVersion(vivaldi[1]);
    primaryBrandVersion = majorVersionOf(primaryUaFullVersion);
  } else if (huawei) {
    primaryBrand = 'HuaweiBrowser';
    primaryUaFullVersion = normalizeFullVersion(huawei[1]);
    primaryBrandVersion = majorVersionOf(primaryUaFullVersion);
  } else if (androidWebView && chrome) {
    // Android WebView reports its own brand; its version follows the WebView/Chromium version.
    primaryBrand = 'Android WebView';
    primaryUaFullVersion = normalizeFullVersion(chrome[1]);
    primaryBrandVersion = majorVersionOf(primaryUaFullVersion);
  } else if (openHarmony) {
    const arkWeb = /ArkWeb\/([\d.]+)/i.exec(ua);
    if (!arkWeb) {
      return undefined;
    }
    primaryBrand = 'ArkWeb';
    primaryUaFullVersion = normalizeFullVersion(arkWeb[1]);
    primaryBrandVersion = majorVersionOf(primaryUaFullVersion);
  } else if (chrome) {
    primaryBrand = 'Google Chrome';
    primaryUaFullVersion = normalizeFullVersion(chrome[1]);
    primaryBrandVersion = majorVersionOf(primaryUaFullVersion);
  } else {
    return undefined;
  }

  let chromiumUaFullVersion = '';
  if (chrome) {
    chromiumUaFullVersion = normalizeFullVersion(chrome[1]);
  } else if (edge) {
    chromiumUaFullVersion = normalizeFullVersion(edge[1]);
  }

  let platform = '';
  let platformVersion = '';
  let architecture = '';
  let bitness = '';
  let wow64 = false;
  let mobile = false;
  let formFactors: Array<webview.UserAgentFormFactor> = [webview.UserAgentFormFactor.DESKTOP];
  let model = '';

  if (openHarmony) {
    platform = 'OpenHarmony';
    const openHarmonyVersion = /OpenHarmony\s+([\d.]+)/i.exec(ua);
    platformVersion = normalizePlatformVersion(openHarmonyVersion ? openHarmonyVersion[1] : '');
    const deviceToken = /Mozilla\/5\.0 \(([^;)]+)/i.exec(ua);
    const device = deviceToken ? deviceToken[1].trim().toLowerCase() : '';
    if (device == 'phone' || device == 'mobile') {
      mobile = true;
      formFactors = [webview.UserAgentFormFactor.MOBILE];
    } else if (device == 'tablet') {
      mobile = false;
      formFactors = [webview.UserAgentFormFactor.TABLET];
    } else {
      mobile = false;
      formFactors = [webview.UserAgentFormFactor.DESKTOP];
    }
    const abi = primaryAbi();
    architecture = architectureOfAbi(abi);
    bitness = bitnessOfAbi(abi);
    try {
      model = deviceInfo.productModel;
    } catch (e) {
      model = '';
    }
  } else if (/Android/i.test(ua)) {
    platform = 'Android';
    const androidVersion = /Android\s+([\d.]+)/i.exec(ua);
    platformVersion = normalizePlatformVersion(androidVersion ? androidVersion[1] : '');
    mobile = /\bMobile\b/i.test(ua);
    formFactors = [mobile ? webview.UserAgentFormFactor.MOBILE : webview.UserAgentFormFactor.TABLET];
    const androidModel = /Android\s+[^;]+;\s*([^;()]+?)\s+Build\//i.exec(ua);
    if (androidModel) {
      model = androidModel[1].trim();
    }
    const abi = primaryAbi();
    architecture = architectureOfAbi(abi);
    bitness = bitnessOfAbi(abi);
  } else if (/Windows NT/i.test(ua)) {
    platform = 'Windows';
    const windowsVersion = /Windows NT\s+([\d.]+)/i.exec(ua);
    platformVersion = normalizePlatformVersion(windowsVersion ? windowsVersion[1] : '');
    architecture = 'x86';
    bitness = /Win64|WOW64|x64|x86_64/i.test(ua) ? '64' : '32';
    // WOW64 means a 32-bit browser binary on 64-bit Windows; bitness still describes the OS/CPU.
    wow64 = /WOW64/i.test(ua);
  } else if (/Macintosh|Mac OS X/i.test(ua) && !/iPhone|iPad|iPod/i.test(ua)) {
    platform = 'macOS';
    const macVersion = /Mac OS X\s+([\d._]+)/i.exec(ua);
    platformVersion = normalizePlatformVersion(macVersion ? macVersion[1].replaceAll('_', '.') : '');
    // Reduced macOS UA strings always say "Intel Mac OS X", but UA-CH architecture is
    // independent of the UA string and Apple Silicon reports arm/64. Follow the real ABI here.
    const abi = primaryAbi();
    architecture = architectureOfAbi(abi);
    bitness = bitnessOfAbi(abi);
    if (!architecture) {
      architecture = 'x86';
      bitness = '64';
    }
  } else if (/Linux/i.test(ua)) {
    platform = 'Linux';
    platformVersion = CHROMIUM_SPOOF_LINUX_PLATFORM_VERSION;
    if (/aarch64|arm64/i.test(ua)) {
      architecture = 'arm';
      bitness = '64';
    } else if (/x86_64|x64/i.test(ua)) {
      architecture = 'x86';
      bitness = '64';
    } else if (/i[3-6]86/i.test(ua)) {
      architecture = 'x86';
      bitness = '32';
    } else {
      architecture = 'x86';
      bitness = '64';
    }
  } else {
    return undefined;
  }

  if (!platformVersion) {
    return undefined;
  }

  return {
    platform: platform,
    platformVersion: platformVersion,
    architecture: architecture,
    bitness: bitness,
    wow64: wow64,
    mobile: mobile,
    formFactors: formFactors,
    model: model,
    primaryBrand: primaryBrand,
    primaryBrandVersion: primaryBrandVersion,
    primaryUaFullVersion: primaryUaFullVersion,
    chromiumUaFullVersion: chromiumUaFullVersion,
    includeArkWeb: !openHarmony && !androidWebView && !huawei && !samsung && !operaGx && !opera && !yandex && !vivaldi && /ArkWeb\//i.test(ua),
    extraBrands: extraBrands
  };
}

function applyChromiumProfile(metadata: webview.UserAgentMetadata, profile: ChromiumSpoofProfile, source: webview.UserAgentMetadata): void {
  metadata.setPlatform(profile.platform);
  metadata.setPlatformVersion(profile.platformVersion);
  if (profile.architecture) {
    metadata.setArchitecture(profile.architecture);
  }
  if (profile.bitness) {
    metadata.setBitness(profile.bitness);
  }
  metadata.setMobile(profile.mobile);
  metadata.setFormFactors(profile.formFactors.slice());
  // Profiles without a UA-derived model (Windows/Linux/macOS browser UAs) leave ArkWeb's default
  // model untouched by product decision. On phones that default is the real product model.
  if (profile.model) {
    metadata.setModel(profile.model);
  }
  metadata.setWow64(profile.wow64);

  const sourceBrands = source.getBrandVersionList();
  const sourceChromiumFullVersion = fullVersionOfBrand(sourceBrands, 'Chromium');
  let chromiumFullVersion = profile.chromiumUaFullVersion;
  if (sourceChromiumFullVersion && majorVersionOf(sourceChromiumFullVersion) == majorVersionOf(chromiumFullVersion)) {
    chromiumFullVersion = sourceChromiumFullVersion;
  }
  let primaryFullVersion = profile.primaryUaFullVersion;
  if (profile.primaryBrand == 'Google Chrome') {
    primaryFullVersion = chromiumFullVersion;
  }

  const brands: Array<webview.UserAgentBrandVersion> = [];
  if (chromiumFullVersion) {
    brands.push(createBrand('Chromium', chromiumFullVersion));
  }
  if (profile.primaryBrand && profile.primaryBrand != 'Chromium') {
    let primaryBrandObject: webview.UserAgentBrandVersion | undefined = undefined;
    if (profile.primaryBrand == 'ArkWeb') {
      primaryBrandObject = findBrand(sourceBrands, 'ArkWeb');
      if (primaryBrandObject) {
        primaryFullVersion = primaryBrandObject.getFullVersion();
      }
    }
    if (!primaryBrandObject) {
      const version = profile.primaryBrandVersion ? profile.primaryBrandVersion : majorVersionOf(primaryFullVersion);
      primaryBrandObject = createBrandWithVersion(profile.primaryBrand, version, primaryFullVersion);
    }
    brands.push(primaryBrandObject);
  }
  for (let i = 0; i < profile.extraBrands.length; i++) {
    const extraBrand = profile.extraBrands[i];
    brands.push(createBrandWithVersion(extraBrand.brand, extraBrand.version, extraBrand.fullVersion));
  }
  if (profile.includeArkWeb && profile.primaryBrand != 'ArkWeb') {
    const arkWebBrand = findBrand(sourceBrands, 'ArkWeb');
    if (arkWebBrand) {
      brands.push(arkWebBrand);
    }
  }
  if (brands.length > 0) {
    metadata.setBrandVersionList(brands);
  }
  if (primaryFullVersion) {
    metadata.setFullVersion(primaryFullVersion);
  }
}

/**
 * Truthful HarmonyOS metadata for non-adapted UAs.
 */
function applyHarmonyProfile(metadata: webview.UserAgentMetadata, source: webview.UserAgentMetadata): void {
  metadata.setPlatform('OpenHarmony');

  const abi = primaryAbi();
  const architecture = architectureOfAbi(abi);
  if (architecture) {
    metadata.setArchitecture(architecture);
  }
  const bitness = bitnessOfAbi(abi);
  if (bitness) {
    metadata.setBitness(bitness);
  }

  // Cross-platform: report the real product model on every form factor. ArkWeb's default only
  // populates it on phones, leaving PC/2in1/tablet empty.
  try {
    const model = deviceInfo.productModel;
    if (model) {
      metadata.setModel(model);
    }
  } catch (e) {
    // Keep the ArkWeb default model if deviceInfo is not available.
  }

  // The top-level full version represents the browser itself, which is ArkWeb.
  if (!source.getFullVersion()) {
    const arkWebFullVersion = fullVersionOfBrand(source.getBrandVersionList(), 'ArkWeb');
    if (arkWebFullVersion) {
      metadata.setFullVersion(arkWebFullVersion);
    }
  }
}

function buildUserAgentMetadata(controller: webview.WebviewController, ua: string, autoMode: boolean): webview.UserAgentMetadata {
  const defaultUA = webview.WebviewController.getDefaultUserAgent();
  const templateUA = defaultUA ? defaultUA : ua;
  const source = controller.getUserAgentMetadata(templateUA);
  const metadata = copyMetadata(source);

  const profile = autoMode ? deriveChromiumProfile(ua) : undefined;
  if (profile) {
    applyChromiumProfile(metadata, profile, source);
  } else {
    applyHarmonyProfile(metadata, source);
  }

  return metadata;
}

/**
 * Resolve the UA this controller actually uses.
 *
 * A controller's custom UA takes priority. Setting the custom UA to an empty string means
 * "use the app-level UA", not "use the system default UA"; if the app-level UA is also empty,
 * ArkWeb falls back to its system default.
 */
function effectiveUserAgent(controller: webview.WebviewController): string {
  try {
    const customUA = controller.getCustomUserAgent();
    if (customUA) {
      return customUA;
    }
  } catch (e) {
    // The controller may not be attached yet; fall through to the app-level/default UA.
  }

  const appUA = getCurrentAppUserAgent();
  if (appUA) {
    return appUA;
  }

  try {
    return webview.WebviewController.getDefaultUserAgent();
  } catch (e) {
    return '';
  }
}

/**
 * Register UA-CH metadata for the UA this controller actually uses.
 *
 * ArkWeb stores metadata per controller and looks it up by the UA string. Reading the effective UA
 * here (instead of trusting a value passed by the caller) keeps metadata correct when a custom UA
 * is empty, when setCustomUserAgent() failed, or when the controller relies on the app-level UA.
 */
export function applyUserAgentClientHints(controller: webview.WebviewController | undefined): void {
  if (!controller) {
    return;
  }
  let ua = '';
  try {
    const strategy = userAgentClientHintsStrategy();
    syncUserAgentClientHintsEnabled(strategy != UACH_STRATEGY_OFF);
    if (strategy == UACH_STRATEGY_OFF) {
      return;
    }
    ua = effectiveUserAgent(controller);
    if (!ua) {
      return;
    }
    const metadata = buildUserAgentMetadata(controller, ua, strategy == UACH_STRATEGY_AUTO);
    controller.setUserAgentMetadata(ua, metadata);

    if (!metadataLogged) {
      metadataLogged = true;
      meow(`UA-CH metadata for [${ua}]: platform=[${metadata.getPlatform()}], platformVersion=[${metadata.getPlatformVersion()}], arch=[${metadata.getArchitecture()}], bitness=[${metadata.getBitness()}], mobile=[${metadata.getMobile()}], formFactors=[${metadata.getFormFactors().join(',')}], model=[${metadata.getModel()}], fullVersion=[${metadata.getFullVersion()}], brands=[${brandsToString(metadata.getBrandVersionList())}]`, 'applyUserAgentClientHints', meowLevel.INFO);
    }
  } catch (e) {
    meow(`Failed to set User-Agent metadata for [${ua}]: ${e}`, 'applyUserAgentClientHints', meowLevel.ERROR);
  }
}
