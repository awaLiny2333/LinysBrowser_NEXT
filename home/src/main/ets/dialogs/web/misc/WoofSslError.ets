import { MooTextModifier } from "../../../components/common/MooTextModifier";
import { standardSpacing } from "../../../components/constants";
import lazy { meow, meowLevel } from "../../../catstypicalframework/utils/catsLogger";
import { meowWebDialogRequest } from "../../../hosts/system/dialogs/classes/meowWebDialogManager";
import { meowUiHost } from "../../../hosts/system/windows/classes/meowUiHost";
import { WoofWebCardFrame } from "../../WoofWebCardFrame";

@ComponentV2
export struct WoofSslErrorCard {
  @Param @Require request: meowWebDialogRequest;
  @Param @Require myUi: meowUiHost;

  build() {
    WoofWebCardFrame({
      origin: this.request.origin,
      domain: this.request.domain,
      title: $r('app.string.SslError_title'),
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
      Text(this.humanDescOfSslError(this.request.param as SslErrorEvent)).attributeModifier(new MooTextModifier()).width('100%').padding(standardSpacing * 1.5);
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
    const data = this.request.param as SslErrorEvent;
    try {
      data.handler.handleConfirm();
    } catch (e) {
      meow(`Failed to handle web dialog: ${e}`, 'WoofSslErrorCard][finish', meowLevel.ERROR);
    } finally {
      this.request.removeFromQueue();
    }
  }

  humanDescOfSslError(e: SslErrorEvent) {
    let error_descs: string[] = ['Invalid (0)', 'HostMismatch (1)', 'DateInvalid (2)', 'Untrusted (3)'];
    return `( o=^•ェ•)o : ${error_descs[e.error as number]}
url: ${e.url}
originalUrl: ${e.originalUrl}
referrer: ${e.referrer}
isFatalError: ${e.isFatalError}
isMainFrame: ${e.isMainFrame}`;
  }
}
