import { defaultInnerRadius, defaultRoundedRadius } from '../catstypicalframework/utils/ui';
import { MooCapsuleButton } from '../components/common/MooCapsuleButton';
import { MooSymbolButton } from '../components/common/MooSymbolButton';
import { MooTextModifier } from '../components/common/MooTextModifier';
import { UniContentCard } from '../components/common/UniContentCard';
import { meowThemeColorType, mooTextType, standardSpacing } from '../components/constants';
import { defaultAnimation, getColor, isPreferRightHand, useEffects } from '../components/settings';

/**
 * Frame for a card in the dialog list inside the web area.
 *
 * It has no CustomDialogController: web cards are normal components in the page
 * tree, are stacked in a List, and close by calling the callbacks passed to
 * this component instead of a window-level dialog controller.
 *
 * The info button left of the close button expands the request's origin and
 * domain, matching the tutorial toggle in WoofUniFrame.
 */
@ComponentV2
struct WoofWebCardFrame {
  // Config
  @Param title: ResourceStr = 'Title';
  @Param origin: string = '';
  @Param domain: string = '';
  @Param @Once shiftBackgroundColor: boolean = false;
  @Param @Once showConfirmButton: boolean = false;
  @Param @Once showCancelButton: boolean = false;
  @Param @Once doubleConfirm: boolean = false;
  // UI
  @Local showInfo: boolean = false;
  @BuilderParam contentsBuilder: () => void;
  // Events
  @Event onConfirm: () => void;
  @Event onCancel: () => void;
  @Event onClose: () => void;

  build() {
    Column() {
      // Title bar. Unlike WoofUniFrame, it is never hidden: a web card may be
      // closed without a global dialog controller or a cancel button.
      Row({ space: standardSpacing * 0.125 }) {
        Text(this.title)
          .attributeModifier(new MooTextModifier(mooTextType.TITLE))
          .maxLines(1)
          .wordBreak(WordBreak.BREAK_ALL)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
        MooSymbolButton({
          icon: $r('sys.symbol.questionmark_circle'),
          onHold: this.showInfo,
          clickAction: () => {
            animateToImmediately(defaultAnimation(), () => {
              this.showInfo = !this.showInfo;
            });
          }
        });
        MooSymbolButton({
          icon: $r('sys.symbol.xmark'),
          clickAction: () => {
            this.onClose();
          }
        });
      }
      .width('100%')
      .padding({ left: 12, right: 10, top: 10, bottom: 7 });

      // Origin and domain of the request, shown by the info button.
      if (this.showInfo) {
        Column() {
          UniContentCard({ roundedRadius: defaultInnerRadius, shiftBackgroundColor: this.shiftBackgroundColor }) {
            Column({ space: standardSpacing * 0.375 }) {
              Row({ space: standardSpacing * 0.25 }) {
                Text($r('app.string.WebDialog_origin')).attributeModifier(new MooTextModifier()).opacity(0.75);
                Text(this.origin || $r('app.string.WebDialog_empty'))
                  .textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE)
                  .copyOption(CopyOptions.LocalDevice)
                  .attributeModifier(new MooTextModifier())
                  .layoutWeight(1)
                  .wordBreak(WordBreak.BREAK_ALL);
              }
              .width('100%')
              .alignItems(VerticalAlign.Top);
              Row({ space: standardSpacing * 0.25 }) {
                Text($r('app.string.WebDialog_domain')).attributeModifier(new MooTextModifier()).opacity(0.75);
                Text(this.domain || $r('app.string.WebDialog_empty'))
                  .textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE)
                  .copyOption(CopyOptions.LocalDevice)
                  .attributeModifier(new MooTextModifier())
                  .layoutWeight(1)
                  .wordBreak(WordBreak.BREAK_ALL);
              }
              .width('100%')
              .alignItems(VerticalAlign.Top);
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start);
          };
        }
        .padding({ left: standardSpacing, right: standardSpacing });
      }

      // Contents
      Column() {
        this.contentsBuilder();
      }
      .width('100%');

      // Confirm / Cancel buttons
      if (this.showConfirmButton) {
        Row({ space: standardSpacing }) {
          if (this.showCancelButton) {
            MooCapsuleButton({
              text: $r('app.string.General_cancel'),
              needDoubleConfirm: this.doubleConfirm,
              clickAction: () => {
                this.onCancel();
              }
            });
          }
          MooCapsuleButton({
            text: $r('app.string.General_confirm'),
            needDoubleConfirm: this.doubleConfirm,
            clickAction: () => {
              this.onConfirm();
            }
          });
        }
        .width('100%')
        .justifyContent(isPreferRightHand() ? FlexAlign.End : FlexAlign.Start)
        .padding(standardSpacing);
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(getColor(this.shiftBackgroundColor && !useEffects() ? meowThemeColorType.PRIMARY : meowThemeColorType.SECONDARY))
    .border({ radius: defaultRoundedRadius, width: useEffects() ? 1 : 0, color: $r('sys.color.icon_fourth') })
    // Keep child backgrounds and effects inside the rounded card.
    .clip(true)
    .useEffect(useEffects(), EffectType.WINDOW_EFFECT)
    .shadow(useEffects() ? ShadowStyle.OUTER_DEFAULT_LG : ShadowStyle.OUTER_FLOATING_SM);
  }
}

export { WoofWebCardFrame };
