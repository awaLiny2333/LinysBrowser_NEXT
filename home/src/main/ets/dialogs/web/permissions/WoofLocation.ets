import { common } from "@kit.AbilityKit";
import { meow, meowLevel } from "../../../catstypicalframework/utils/catsLogger";
import { requestUserPermission } from "../../../catstypicalframework/utils/permission";
import { defaultInnerRadius } from "../../../catstypicalframework/utils/ui";
import { MooCapsuleButton } from "../../../components/common/MooCapsuleButton";
import { MooTextModifier } from "../../../components/common/MooTextModifier";
import { UniContentCard } from "../../../components/common/UniContentCard";
import { UniRowOfCapsuleButtons } from "../../../components/common/UniRowOfCapsuleButtons";
import { standardSpacing, WebPermissionEntry, WebPermissionOption } from "../../../components/constants";
import { meowTabInfo } from "../../../hosts/app/tabs/classes/meowTabInfo";
import { persistDomainWebPermission } from "../../../hosts/app/tabs/scripts/permissions";
import { meowWebDialogRequest } from "../../../hosts/system/dialogs/classes/meowWebDialogManager";
import { meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { WoofWebCardFrame } from "../../WoofWebCardFrame";

@ComponentV2
export struct WoofWebGeolocationCard {
  @Param @Require request: meowWebDialogRequest;
  @Param @Require myUi: meowUiHost;

  get data(): OnGeolocationShowEvent {
    return (this.request.param as [OnGeolocationShowEvent, meowTabInfo])[0];
  }

  get tabInfo(): meowTabInfo {
    return (this.request.param as [OnGeolocationShowEvent, meowTabInfo])[1];
  }

  get origin(): string {
    return this.request.origin || this.data.origin;
  }

  get domain(): string {
    return this.request.domain;
  }

  build() {
    WoofWebCardFrame({
      origin: this.request.origin,
      domain: this.request.domain,
      title: $r('app.string.Geolocation_title'),
      onClose: () => {
        this.request.dismissFromUser();
      }
    }) {
      Column() {
        UniContentCard({ roundedRadius: defaultInnerRadius, space: standardSpacing }) {
          Text(`󰆳  ${this.origin}`).attributeModifier(new MooTextModifier()).width('100%');
          // Allow deny buttons
          UniRowOfCapsuleButtons() {
            MooCapsuleButton({
              text: $r('app.string.General_allow'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.allow();
              }
            });
            MooCapsuleButton({
              text: $r('app.string.General_deny'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.deny();
              }
            });
          };
          // Persisted allow / deny
          UniRowOfCapsuleButtons({ vertical: !this.myUi.myLayout.wideMode }) {
            MooCapsuleButton({
              text: $r('app.string.General_allow_persisted'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.allow(true);
              }
            });
            MooCapsuleButton({
              text: $r('app.string.General_deny_persisted'),
              needDoubleConfirm: true,
              clickAction: () => {
                this.deny(true);
              }
            });
          };
        };
      }.padding(standardSpacing);
    };
  }

  async allow(persisted: boolean = false) {
    if (this.request.resolved) {
      return;
    }
    this.request.resolved = true;
    try {
      if (persisted && this.domain) {
        this.rememberSessionExtraPolicy(WebPermissionOption.AUTO_PERMIT);
        persistDomainWebPermission(this.origin, WebPermissionEntry.GEOLOCATION, WebPermissionOption.AUTO_PERMIT, this.domain);
      }
      await this.requestPermissionFromSystem();
      if (this.request.cancelled) {
        meow('Geolocation request cancelled because the tab is sleeping or closing, or the window is closing.', 'WoofWebGeolocationCard][allow', meowLevel.WARN);
        return;
      }
      this.data.geolocation.invoke(this.data.origin, true, false);
    } catch (e) {
      meow(`Failed to allow geolocation: ${e}`, 'WoofWebGeolocationCard][allow', meowLevel.ERROR);
      if (!this.request.cancelled) {
        try {
          // Call the ArkWeb geolocation callback even though allowing it failed.
          this.data.geolocation.invoke(this.data.origin, false, false);
        } catch (e2) {
          meow(`Failed to deny geolocation after the allow path failed: ${e2}`, 'WoofWebGeolocationCard][allow', meowLevel.ERROR);
        }
      }
    } finally {
      this.request.removeFromQueue();
    }
  }

  deny(persisted: boolean = false) {
    if (this.request.resolved) {
      return;
    }
    this.request.resolved = true;
    try {
      if (persisted && this.domain) {
        try {
          this.rememberSessionExtraPolicy(WebPermissionOption.AUTO_DENY);
          persistDomainWebPermission(this.origin, WebPermissionEntry.GEOLOCATION, WebPermissionOption.AUTO_DENY, this.domain);
        } catch (e) {
          meow(`Failed to save persisted geolocation deny: ${e}`, 'WoofWebGeolocationCard][deny', meowLevel.ERROR);
        }
      }
      this.data.geolocation.invoke(this.data.origin, false, false);
    } catch (e) {
      meow(`Failed to deny geolocation: ${e}`, 'WoofWebGeolocationCard][deny', meowLevel.ERROR);
    } finally {
      this.request.removeFromQueue();
    }
  }

  rememberSessionExtraPolicy(policy: WebPermissionOption) {
    if (this.domain && this.domain == (this.tabInfo.domain || '')) {
      this.tabInfo.geolocationPolicy = policy;
    }
  }

  async requestPermissionFromSystem() {
    const context = this.tabInfo.myUi.myTabs.uiContext.getHostContext() as common.UIAbilityContext | undefined;
    if (!context) {
      throw new Error('UIAbilityContext is unavailable for the geolocation permission request');
    }
    await requestUserPermission(context, ['ohos.permission.LOCATION', 'ohos.permission.APPROXIMATELY_LOCATION']);
  }
}
