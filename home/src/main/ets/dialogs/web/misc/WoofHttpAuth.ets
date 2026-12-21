import { MooTextInputV2 } from "../../../components/common/MooTextInputV2";
import { MooTextModifier } from "../../../components/common/MooTextModifier";
import { standardSpacing } from "../../../components/constants";
import lazy { meow, meowLevel } from "../../../catstypicalframework/utils/catsLogger";
import { meowWebDialogRequest } from "../../../hosts/system/dialogs/classes/meowWebDialogManager";
import { meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { WoofWebCardFrame } from "../../WoofWebCardFrame";

@ComponentV2
export struct WoofHttpAuthCard {
  @Param @Require request: meowWebDialogRequest;
  @Param @Require myUi: meowUiHost;

  build() {
    WoofWebCardFrame({
      origin: this.request.origin,
      domain: this.request.domain,
      title: $r('app.string.HttpAuth_title'),
      shiftBackgroundColor: true,
      showConfirmButton: true,
      showCancelButton: true,
      onConfirm: () => {
        this.finish(true);
      },
      onCancel: () => {
        this.finish(false);
      },
      onClose: () => {
        this.finish(false);
      }
    }) {
      Column({ space: standardSpacing }) {
        Text(`Host: ${(this.request.param as OnHttpAuthRequestEvent).host}`).attributeModifier(new MooTextModifier()).width('100%').padding({ left: standardSpacing * 0.5, right: standardSpacing * 0.5 });
        Text(`Realm: ${(this.request.param as OnHttpAuthRequestEvent).realm}`).attributeModifier(new MooTextModifier()).width('100%').padding({ left: standardSpacing * 0.5, right: standardSpacing * 0.5 });
        MooTextInputV2({
          type: InputType.USER_NAME,
          text: this.request.username,
          myId: `WoofHttpAuth_username_${this.request.id}`,
          placeholder: $r('app.string.General_username'),
          onChange: (value) => {
            this.request.username = value;
          },
          onSubmit: () => {
            focusControl.requestFocus(`WoofHttpAuth_password_${this.request.id}`);
          }
        });
        MooTextInputV2({
          type: InputType.Password,
          text: this.request.password,
          myId: `WoofHttpAuth_password_${this.request.id}`,
          placeholder: $r('app.string.General_password'),
          onChange: (value) => {
            this.request.password = value;
          },
          onSubmit: () => {
            this.finish(true);
          }
        });
      }.padding(standardSpacing);
    };
  }

  finish(confirm: boolean) {
    if (this.request.resolved) {
      return;
    }
    if (!confirm) {
      this.request.dismissFromUser();
      return;
    }
    this.request.resolved = true;
    const data = this.request.param as OnHttpAuthRequestEvent;
    try {
      data.handler.confirm(this.request.username, this.request.password);
    } catch (e) {
      meow(`Failed to handle web dialog: ${e}`, 'WoofHttpAuthCard][finish', meowLevel.ERROR);
    } finally {
      this.request.removeFromQueue();
    }
  }
}
