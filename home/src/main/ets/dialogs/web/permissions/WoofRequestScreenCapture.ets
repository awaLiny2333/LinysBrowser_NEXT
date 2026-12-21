import { meow, meowLevel } from "../../../catstypicalframework/utils/catsLogger";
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
export struct WoofRequestScreenCaptureCard {
  @Param @Require request: meowWebDialogRequest;
  @Param @Require myUi: meowUiHost;

  get data(): OnScreenCaptureRequestEvent {
    return (this.request.param as [OnScreenCaptureRequestEvent, meowTabInfo])[0];
  }

  get tabInfo(): meowTabInfo {
    return (this.request.param as [OnScreenCaptureRequestEvent, meowTabInfo])[1];
  }

  get origin(): string {
    return this.request.origin || this.data.handler.getOrigin();
  }

  get domain(): string {
    return this.request.domain;
  }

  build() {
    WoofWebCardFrame({
      origin: this.request.origin,
      domain: this.request.domain,
      title: $r('app.string.ScreenCapture_title'),
      onClose: () => {
        this.request.dismissFromUser();
      }
    }) {
      Column() {
        UniContentCard({ roundedRadius: defaultInnerRadius, space: standardSpacing }) {
          Text(`󰕝  ${this.origin}`).attributeModifier(new MooTextModifier()).width('100%');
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

  allow(persisted: boolean = false) {
    if (this.request.resolved) {
      return;
    }
    this.request.resolved = true;
    try {
      if (persisted && this.domain) {
        this.rememberSessionExtraPolicy(WebPermissionOption.AUTO_PERMIT);
        persistDomainWebPermission(this.origin, WebPermissionEntry.SCREEN_CAPTURE, WebPermissionOption.AUTO_PERMIT, this.domain);
      }
      this.data.handler.grant({ captureMode: WebCaptureMode.HOME_SCREEN });
    } catch (e) {
      meow(`Failed to allow screen capture: ${e}`, 'WoofRequestScreenCaptureCard][allow', meowLevel.ERROR);
      try {
        // Call the ArkWeb screen-capture callback even though allowing it failed.
        this.data.handler.deny();
      } catch (e2) {
        meow(`Failed to deny screen capture after the allow path failed: ${e2}`, 'WoofRequestScreenCaptureCard][allow', meowLevel.ERROR);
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
          persistDomainWebPermission(this.origin, WebPermissionEntry.SCREEN_CAPTURE, WebPermissionOption.AUTO_DENY, this.domain);
        } catch (e) {
          meow(`Failed to save persisted screen-capture deny: ${e}`, 'WoofRequestScreenCaptureCard][deny', meowLevel.ERROR);
        }
      }
      this.data.handler.deny();
    } catch (e) {
      meow(`Failed to deny screen capture: ${e}`, 'WoofRequestScreenCaptureCard][deny', meowLevel.ERROR);
    } finally {
      this.request.removeFromQueue();
    }
  }

  rememberSessionExtraPolicy(policy: WebPermissionOption) {
    if (this.domain && this.domain == (this.tabInfo.domain || '')) {
      this.tabInfo.screenCapturePolicy = policy;
    }
  }
}
