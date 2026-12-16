// SPDX-License-Identifier: GPL-3.0-or-later
//
// Values that Caelestia Shell itself keeps as literals in its components:
// outline strokes, state opacities, elevation ramp, keyboard case geometry and
// the few playback/polling intervals copied from the reference implementation.
// They live here so the UI files do not carry stray numbers; see the allowlist
// in docs/SPEC.md.

.pragma library

// Shell StyledTextField / StateLayer / ButtonBase / StyledSwitch.
var strokeThin = 1;
var strokeThick = 2;
var stateHover = 0.08;
var statePress = 0.1;
var disabledContainer = 0.1;
var disabledContent = 0.38;
var scrimOpacity = 0.45;
var closePressScale = 0.8;
var shapeMorphExpansion = 24;
var rippleEndFactor = 1.3;

// Shell LoadingIndicator and StyledProgressBar.
var loadingMorphInterval = 650;
var loadingRotationDuration = 4666;
var progressWaveDuration = 1000;

// Shell StyledFlickable fake flick; daemon socket reconnect; UI debounce.
var fakeFlickInterval = 10;
var reconnectInterval = 1500;
var sliderDebounce = 250;
var musicPollInterval = 66;

// Shell Menu uses Elevation level 2 (dp ramp [0, 1, 3, 6, 8, 12]).
var elevationRamp = [0, 1, 3, 6, 8, 12];
var elevationShadowOpacity = 0.7;
function elevation(level) {
    const dp = elevationRamp[Math.max(0, Math.min(elevationRamp.length - 1, level))];
    return {
        blur: Math.pow(dp * 5, 0.7),
        spread: -dp * 0.3 + Math.pow(dp * 0.1, 2),
        offsetY: dp / 2
    };
}

// Physical 84-key deck geometry (17.25u case ported from the reference app).
var deckKeyHeight = 0.78;
var deckRowGap = 0.08;
var deckInset = 0.06;
var deckPressScale = 0.96;
var deckLabelMin = 7;
var deckSubMin = 6;
var deckSubMax = 10;
var deckLabelFactor = 0.26;
var deckSubFactor = 0.72;
var deckLabelWithSub = 0.86;
var deckTopShare = 0.58;
var deckSubShare = 0.42;
var deckMargin = 2;
var deckMutedOpacity = 0.7;
var deckPlateOpacity = 0.8;
var deckPlateLetterSpacing = 0.5;
var deckPlateX = 15.28;
var deckPlateWidth = 1.9;
