import { MooTextModifier } from "../../../components/common/MooTextModifier";
import { standardSpacing } from "../../../components/constants";
import lazy { meow, meowLevel } from "../../../catstypicalframework/utils/catsLogger";
import { meowWebDialogRequest } from "../../../hosts/system/dialogs/classes/meowWebDialogManager";
import { meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { WoofWebCardFrame } from "../../WoofWebCardFrame";

@ComponentV2
export struct WoofConfirmCard {
  @Param @Require request: meowWebDialogRequest;
  @Param @Require myUi: meowUiHost;

  build() {
    WoofWebCardFrame({
      origin: this.request.origin,
      domain: this.request.domain,
      title: (this.request.param as OnConfirmEvent).url,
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
      Text((this.request.param as OnConfirmEvent).message).attributeModifier(new MooTextModifier()).width('100%').padding(standardSpacing * 1.5);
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
    const data = this.request.param as OnConfirmEvent;
    try {
      data.result.handleConfirm();
    } catch (e) {
      meow(`Failed to handle web dialog: ${e}`, 'WoofConfirmCard][finish', meowLevel.ERROR);
    } finally {
      this.request.removeFromQueue();
    }
  }
}
