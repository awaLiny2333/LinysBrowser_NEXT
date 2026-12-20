import { useEffects, getColor } from '../settings';
import { TabSegmentButtonV2, SegmentButtonV2Items } from '@kit.ArkUI';
import { resourceColor2Metrics } from '../../catstypicalframework/utils/resource';
import { meowThemeColorType } from '../constants';

/**
 * The encapsulated TabSegmentButtonV2 component.
 *
 * selectedIndex is controlled by the parent. Parent updates only change the displayed selection;
 * onSelected is emitted from onItemClicked, so syncing a selection from another window cannot echo
 * back as a new onSelected call.
 */
@ComponentV2
struct MooTabSegmentV2 {
  @Param selectedIndex: number = 0;
  @Param @Require items: SegmentButtonV2Items;
  @Event onSelected: (index: number) => void;

  build() {
    TabSegmentButtonV2({
      items: this.items,
      selectedIndex: this.selectedIndex!!,
      itemSelectedFontWeight: FontWeight.Bold,
      itemFontWeight: FontWeight.Normal,
      buttonBackgroundColor: resourceColor2Metrics(useEffects() ? $r('app.color.blur_background_contrast') : getColor(meowThemeColorType.SECONDARY)),
      itemFontColor: resourceColor2Metrics(getColor(meowThemeColorType.FONT)),
      itemSelectedBackgroundColor: resourceColor2Metrics(useEffects() ? getColor(meowThemeColorType.PRIMARY) : getColor(meowThemeColorType.FONT)),
      itemSelectedFontColor: useEffects() ? undefined : resourceColor2Metrics(getColor(meowThemeColorType.PRIMARY)),
      onItemClicked: (index) => {
        this.onSelected(index);
      }
    }).border(useEffects() ? { width: 1, color: $r('sys.color.icon_fourth'), radius: 22 } : { width: 0 }).opacity(0.9);
  }
}

export { MooTabSegmentV2 };

export const MooTabSegmentV2Height: number = 40;
