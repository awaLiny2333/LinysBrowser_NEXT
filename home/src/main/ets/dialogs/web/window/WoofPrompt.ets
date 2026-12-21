import { MooTextInputV2 } from "../../../components/common/MooTextInputV2";
import { MooTextModifier } from "../../../components/common/MooTextModifier";
import { standardSpacing } from "../../../components/constants";
import lazy { meow, meowLevel } from "../../../catstypicalframework/utils/catsLogger";
import { meowWebDialogRequest } from "../../../hosts/system/dialogs/classes/meowWebDialogManager";
import { meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { WoofWebCardFrame } from "../../WoofWebCardFrame";

@ComponentV2
export struct WoofPromptCard {
  @Param @Require request: meowWebDialogRequest;
  @Param @Require myUi: meowUiHost;

  aboutToAppear(): void {
    if (!this.request.promptInitialized) {
      this.request.promptValue = (this.request.param as OnPromptEvent).value || '';
      this.request.promptInitialized = true;
    }
  }

  build() {
    WoofWebCardFrame({
      origin: this.request.origin,
      domain: this.request.domain,
      title: (this.request.param as OnPromptEvent).url,
      shiftBackgroundColor: true,
      showConfirmButton: true,
      showCancelButton: true,
      doubleConfirm: true,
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
        Text((this.request.param as OnPromptEvent).message).attributeModifier(new MooTextModifier()).width('100%').padding(standardSpacing * 0.5);
        MooTextInputV2({
          text: this.request.promptValue,
          onChange: (value) => {
            this.request.promptValue = value;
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
    const data = this.request.param as OnPromptEvent;
    try {
      data.result.handlePromptConfirm(this.request.promptValue || '');
    } catch (e) {
      meow(`Failed to handle web dialog: ${e}`, 'WoofPromptCard][finish', meowLevel.ERROR);
    } finally {
      this.request.removeFromQueue();
    }
  }
}
