// SPDX-License-Identifier: GPL-3.0-or-later
//
// Host-side checks for the music analyzer and multi-stream mixing.

#include "MusicRenderer.h"

#include <QByteArray>
#include <QVector>

#include <cmath>
#include <cstdio>

namespace {

int failures = 0;

void check(bool ok, const char *what)
{
    if (!ok) {
        std::fprintf(stderr, "FAIL: %s\n", what);
        ++failures;
    }
}

QByteArray makeTone(double frequency, int frames)
{
    QByteArray out(frames * 4, '\0');
    auto *samples = reinterpret_cast<qint16 *>(out.data());
    for (int i = 0; i < frames; ++i) {
        const qint16 value = static_cast<qint16>(std::lround(12000.0 * std::sin(2.0 * M_PI * frequency * i / 16000.0)));
        samples[i * 2] = value;
        samples[i * 2 + 1] = value;
    }
    return out;
}

QByteArray constantSamples(qint16 left, qint16 right, int frames)
{
    QByteArray out(frames * 4, '\0');
    auto *samples = reinterpret_cast<qint16 *>(out.data());
    for (int i = 0; i < frames; ++i) {
        samples[i * 2] = left;
        samples[i * 2 + 1] = right;
    }
    return out;
}

} // namespace

int main()
{
    const MusicAnalysis silence = analyzeMusicFrame(QByteArray(2048, '\0'), 65);
    check(silence.level == 0.0, "silence level is zero");
    check(silence.bands.size() == MusicBandCount, "silence has 16 bands");
    for (double band : silence.bands)
        check(band == 0.0, "silence band is zero");

    const MusicAnalysis tone = analyzeMusicFrame(makeTone(250.0, 512), 65);
    check(tone.bands.size() == MusicBandCount, "tone has 16 bands");
    check(std::abs(tone.rawRms - 8485.28) < 1.0, "tone RMS parity");
    check(std::abs(tone.level - 1.0) < 0.0005, "tone level parity");
    int peak = 0;
    for (int i = 1; i < tone.bands.size(); ++i) {
        if (tone.bands.at(i) > tone.bands.at(peak))
            peak = i;
    }
    check(peak == 3, "250 Hz peaks in the 250 Hz band");
    check(std::abs(tone.bands.at(3) - 1.0) < 0.002, "peak band parity");

    QVector<QByteArray> streams {
        constantSamples(100, 200, 1024),
        constantSamples(50, -20, 512) + QByteArray(2, '\0'),
    };
    const QByteArray first = mixMusicTick(&streams, 2048);
    check(first.size() == 2048, "first mixed frame size");
    const auto *samples = reinterpret_cast<const qint16 *>(first.constData());
    check(samples[0] == 150 && samples[1] == 180, "two streams are summed in the first frame");
    check(streams.at(0).size() == 2048, "first stream keeps its remaining frame");
    check(streams.at(1).size() == 2, "second stream never drops partial bytes");

    const QByteArray second = mixMusicTick(&streams, 2048);
    check(second.size() == 2048, "second mixed frame size");
    const auto *secondSamples = reinterpret_cast<const qint16 *>(second.constData());
    check(secondSamples[0] == 100 && secondSamples[1] == 200, "continuous stream continues without a gap");
    check(streams.at(0).isEmpty(), "first stream drained");
    check(mixMusicTick(&streams, 2048).isEmpty(), "no data means no frame");

    if (failures == 0)
        std::printf("music tests: ok\n");
    return failures == 0 ? 0 : 1;
}
