import { webview } from "@kit.ArkWeb";
import lazy { deviceInfo } from "@kit.BasicServicesKit";
import lazy { meow, meowLevel } from "../../../../catstypicalframework/utils/catsLogger";
import lazy { getCurrentAppUserAgent } from "../settings";

let userAgentClientHintsEnabled = false;
let metadataLogged = false;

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
 * User-Agent Client Hints are disabled by default in ArkWeb.
 * This is a process-wide switch, so it is safe (and intentional) to call it for every controller.
 */
function ensureUserAgentClientHintsEnabled(): void {
  if (userAgentClientHintsEnabled) {
    return;
  }
  try {
    if (!webview.WebviewController.getUserAgentClientHintsEnabled()) {
      webview.WebviewController.setUserAgentClientHintsEnabled(true);
    }
    userAgentClientHintsEnabled = true;
    meow('User-Agent Client Hints enabled.', 'ensureUserAgentClientHintsEnabled', meowLevel.INFO);
  } catch (e) {
    meow(`Failed to enable User-Agent Client Hints: ${e}`, 'ensureUserAgentClientHintsEnabled', meowLevel.ERROR);
  }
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

/**
 * Copy a metadata object so that the defaults returned by the framework are never mutated in place.
 * Empty values in a UserAgentMetadata mean "use the ArkWeb default", so every field we know is copied explicitly.
 */
function copyMetadata(source: webview.UserAgentMetadata): webview.UserAgentMetadata {
  const result = new webview.UserAgentMetadata();

  const sourceBrands = source.getBrandVersionList();
  const brands: Array<webview.UserAgentBrandVersion> = [];
  for (let i = 0; i < sourceBrands.length; i++) {
    const brand = new webview.UserAgentBrandVersion();
    brand.setBrand(sourceBrands[i].getBrand());
    brand.setMajorVersion(sourceBrands[i].getMajorVersion());
    brand.setFullVersion(sourceBrands[i].getFullVersion());
    brands.push(brand);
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
 * Build the metadata for our real HarmonyOS environment.
 *
 * ArkWeb's default metadata already contains the Chromium/ArkWeb brands, OpenHarmony platform,
 * OpenHarmony platform version, device form factor and mobile flag. We make the architecture/bitness
 * explicit from the ABI of the running process, fill the top-level full version from the ArkWeb brand,
 * and fill the product model on every form factor (ArkWeb itself leaves model empty on PC/2in1/tablet).
 *
 * This function does not inspect the UA string; every controller reports the same real environment.
 */
function buildHarmonyMetadata(controller: webview.WebviewController, ua: string): webview.UserAgentMetadata {
  const defaultUA = webview.WebviewController.getDefaultUserAgent();
  const templateUA = defaultUA ? defaultUA : ua;
  const source = controller.getUserAgentMetadata(templateUA);
  const metadata = copyMetadata(source);

  // Real OS identity of this device.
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
    ensureUserAgentClientHintsEnabled();
    ua = effectiveUserAgent(controller);
    if (!ua) {
      return;
    }
    const metadata = buildHarmonyMetadata(controller, ua);
    controller.setUserAgentMetadata(ua, metadata);

    if (!metadataLogged) {
      metadataLogged = true;
      meow(`UA-CH metadata for [${ua}]: platform=[${metadata.getPlatform()}], platformVersion=[${metadata.getPlatformVersion()}], arch=[${metadata.getArchitecture()}], bitness=[${metadata.getBitness()}], mobile=[${metadata.getMobile()}], formFactors=[${metadata.getFormFactors().join(',')}], model=[${metadata.getModel()}], fullVersion=[${metadata.getFullVersion()}], brands=[${brandsToString(metadata.getBrandVersionList())}]`, 'applyUserAgentClientHints', meowLevel.INFO);
    }
  } catch (e) {
    meow(`Failed to set User-Agent metadata for [${ua}]: ${e}`, 'applyUserAgentClientHints', meowLevel.ERROR);
  }
}
