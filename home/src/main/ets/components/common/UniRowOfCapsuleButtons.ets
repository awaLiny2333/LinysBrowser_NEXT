import { standardSpacing } from '../constants';
import { isPreferRightHand } from '../settings';

/**
 * The special container to fit capsule buttons, smart reachability compatible.
 * Uses one row by default; set vertical to stack them.
 */
@ComponentV2
struct UniRowOfCapsuleButtons {
  @BuilderParam contentsBuilder: () => void;
  @Param vertical: boolean = false;

  build() {
    if (this.vertical) {
      Column({ space: standardSpacing }) {
        this.contentsBuilder();
      }
      // Keep the primary (first) button at the bottom corner in vertical mode.
      .reverse(true)
      .alignItems(isPreferRightHand() ? HorizontalAlign.End : HorizontalAlign.Start)
      .alignSelf(isPreferRightHand() ? ItemAlign.End : ItemAlign.Start);
    } else {
      Row({ space: standardSpacing }) {
        this.contentsBuilder();
      }
      .direction(isPreferRightHand() ? Direction.Rtl : Direction.Ltr)
      .alignSelf(isPreferRightHand() ? ItemAlign.End : ItemAlign.Start);
    }
  }
}

export { UniRowOfCapsuleButtons };
