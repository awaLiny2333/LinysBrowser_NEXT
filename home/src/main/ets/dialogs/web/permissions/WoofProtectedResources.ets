/**
 * Card for web Protected Resources: MIDI, video, audio, and sensors.
 */

import { common } from "@kit.AbilityKit";
import { meow, meowLevel } from "../../../catstypicalframework/utils/catsLogger";
import { MooCapsuleButton } from "../../../components/common/MooCapsuleButton";
import { MooTextModifier } from "../../../components/common/MooTextModifier";
import { UniContentCard } from "../../../components/common/UniContentCard";
import { UniRowOfCapsuleButtons } from "../../../components/common/UniRowOfCapsuleButtons";
import { protectedResourcesWebPermission, standardSpacing, WebPermissionOption } from "../../../components/constants";
import { defaultAnimation } from "../../../components/settings";
import { meowTabInfo } from "../../../hosts/app/tabs/classes/meowTabInfo";
import { persistDomainWebPermission, rememberProtectedResource } from "../../../hosts/app/tabs/scripts/permissions";
import { meowWebDialogRequest } from "../../../hosts/system/dialogs/classes/meowWebDialogManager";
import { meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { WoofWebCardFrame } from "../../WoofWebCardFrame";

@ComponentV2
export struct WoofProtectedResourcesCard {
  @Param @Require request: meowWebDialogRequest;
  @Param @Require myUi: meowUiHost;

  get data(): OnPermissionRequestEvent {
    return (this.request.param as [OnPermissionRequestEvent, meowTabInfo])[0];
  }

  get tabInfo(): meowTabInfo {
    return (this.request.param as [OnPermissionRequestEvent, meowTabInfo])[1];
  }

  get origin(): string {
    return this.request.origin || this.data.request.getOrigin();
  }

  get domain(): string {
    return this.request.domain;
  }

  build() {
    WoofWebCardFrame({
      origin: this.request.origin,
      domain: this.request.domain,
      title: $r('app.string.ProtectedResources_title'),
      onClose: () => {
        this.request.dismissFromUser();
      }
    }) {
      Column({ space: standardSpacing * 0.75 }) {
        Text(this.origin).attributeModifier(new MooTextModifier()).width('100%').padding(standardSpacing * 0.5).opacity(0.75);
        Repeat(this.request.remainingProtectedResources)
          .each((item: RepeatItem<string>) => {
            UniContentCard({ space: standardSpacing }) {
              Text($r('app.string.ProtectedResources_desc_'.concat(item.item))).attributeModifier(new MooTextModifier()).width('100%').padding(standardSpacing * 0.25);
              // Allow deny buttons
              UniRowOfCapsuleButtons() {
                MooCapsuleButton({
                  text: $r('app.string.General_allow'),
                  needDoubleConfirm: true,
                  clickAction: () => {
                    this.request.allowedProtectedResources.push(item.item);
                    animateToImmediately(defaultAnimation(), () => {
                      this.request.remainingProtectedResources.splice(item.index, 1);
                    });
                    this.checkSubmit();
                  }
                });
                MooCapsuleButton({
                  text: $r('app.string.General_deny'),
                  needDoubleConfirm: true,
                  clickAction: () => {
                    this.request.deniedProtectedResources.push(item.item);
                    animateToImmediately(defaultAnimation(), () => {
                      this.request.remainingProtectedResources.splice(item.index, 1);
                    });
                    this.checkSubmit();
                  }
                });
              };
              // Persisted allow / deny
              UniRowOfCapsuleButtons({ vertical: !this.myUi.myLayout.wideMode }) {
                MooCapsuleButton({
                  text: $r('app.string.General_allow_persisted'),
                  needDoubleConfirm: true,
                  clickAction: () => {
                    this.request.allowedProtectedResources.push(item.item);
                    animateToImmediately(defaultAnimation(), () => {
                      this.request.remainingProtectedResources.splice(item.index, 1);
                    });

                    // Persistence
                    this.rememberSessionProtectedResource(item.item, true);
                    this.persistProtectedResource(item.item, WebPermissionOption.AUTO_PERMIT);

                    this.checkSubmit();
                  }
                });
                MooCapsuleButton({
                  text: $r('app.string.General_deny_persisted'),
                  needDoubleConfirm: true,
                  clickAction: () => {
                    this.request.deniedProtectedResources.push(item.item);
                    animateToImmediately(defaultAnimation(), () => {
                      this.request.remainingProtectedResources.splice(item.index, 1);
                    });

                    // Persistence
                    this.rememberSessionProtectedResource(item.item, false);
                    this.persistProtectedResource(item.item, WebPermissionOption.AUTO_DENY);

                    this.checkSubmit();
                  }
                });
              };
            };
          })
          .key((resource) => resource);
      }.padding(standardSpacing);
    };
  }

  /**
   * Adds one protected resource to the current page's allowed or auto-deny list
   * in memory, but only when this request belongs to the current page domain.
   */
  rememberSessionProtectedResource(resource: string, allowed: boolean) {
    if (this.domain && this.domain == (this.tabInfo.domain || '')) {
      rememberProtectedResource(this.tabInfo.allowedProtectedResources, this.tabInfo.autoDenyProtectedResources, resource, allowed);
    }
  }

  /**
   * Saves the given protected-resource option for this request's domain in settings.
   */
  persistProtectedResource(resource: string, option: WebPermissionOption) {
    // An empty domain means the request origin could not be resolved. Do not
    // persist the choice under another site.
    if (!this.domain) {
      return;
    }
    const permissionEntry = protectedResourcesWebPermission.get(resource);
    if (permissionEntry === undefined) {
      meow(`Cannot persist protected resource: unmapped entry [${resource}].`, 'WoofProtectedResources][persistProtectedResource', meowLevel.WARN);
      return;
    }
    try {
      persistDomainWebPermission(this.origin, permissionEntry, option, this.domain);
    } catch (e) {
      // The click handler must still call checkSubmit so the ArkWeb callback is answered.
      meow(`Failed to save protected resource [${resource}] for [${this.origin}]: ${e}`, 'WoofProtectedResources][persistProtectedResource', meowLevel.ERROR);
    }
  }

  async checkSubmit() {
    if (this.request.remainingProtectedResources.length > 0) {
      // Not yet.
      return;
    }
    if (this.request.resolved) {
      return;
    }
    this.request.resolved = true;

    try {
      const context = this.tabInfo.myUi.myTabs.uiContext.getHostContext() as common.UIAbilityContext | undefined;
      await this.tabInfo.completeProtectedResourceRequest(this.data, this.request.allowedProtectedResources, this.request.deniedProtectedResources, context, () => this.request.cancelled, this.domain);
    } catch (e) {
      meow(`Failed to handle protected resource request: ${e}`, 'WoofProtectedResources][checkSubmit', meowLevel.ERROR);
      if (!this.request.cancelled) {
        try {
          this.data.request.grant([]);
        } catch (e2) {
          meow(`Failed to deny protected resources after an error: ${e2}`, 'WoofProtectedResources][checkSubmit', meowLevel.ERROR);
        }
      }
    } finally {
      this.request.removeFromQueue();
    }
  }

}
