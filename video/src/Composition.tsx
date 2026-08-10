import { Composition } from "remotion";
import { Scene } from "./scene/Scene";
import { FPS, HEIGHT, SCENE_DURATION, WIDTH } from "./scene/constants";
import { Beat1 } from "./beat1/Beat1";
import { BEAT_DURATION } from "./beat1/constants";
import { FinalCut } from "./final/FinalCut";
import { FeatureCard } from "./final/FeatureCard";
import { SubmissionCut } from "./final/SubmissionCut";
import {
  FEATURES_FRAMES,
  FINAL_DURATION,
  SUBMISSION_DURATION,
} from "./final/constants";

export const MyComposition = () => {
  return (
    <>
      {/* The one that ships: the delivered export plus this round of edits. */}
      <Composition
        id="SubmissionCut"
        component={SubmissionCut}
        durationInFrames={SUBMISSION_DURATION}
        fps={FPS}
        width={WIDTH}
        height={HEIGHT}
      />
      {/* The cut assembled from the original beat clips, kept for reference. */}
      <Composition
        id="FinalCut"
        component={FinalCut}
        durationInFrames={FINAL_DURATION}
        fps={FPS}
        width={WIDTH}
        height={HEIGHT}
      />
      <Composition
        id="FeatureCard"
        component={FeatureCard}
        durationInFrames={FEATURES_FRAMES}
        fps={FPS}
        width={WIDTH}
        height={HEIGHT}
      />
      <Composition
        id="Beat1Intro"
        component={Beat1}
        durationInFrames={BEAT_DURATION}
        fps={FPS}
        width={WIDTH}
        height={HEIGHT}
      />
      <Composition
        id="ScamTriageScene"
        component={Scene}
        durationInFrames={SCENE_DURATION}
        fps={FPS}
        width={WIDTH}
        height={HEIGHT}
      />
    </>
  );
};
