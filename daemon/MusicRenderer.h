// SPDX-License-Identifier: GPL-3.0-or-later
//
// LED visualisation for the music mode, ported from the Python prototype
// (docs/reference/io-type84/io_type84/music.py). The grid is the physical
// 6x16 key matrix; the renderer returns one colour per key in ALL_KEYS order.

#pragma once

#include <QByteArray>
#include <QPoint>
#include <QString>
#include <QVector>

struct LedColor {
    int r = 0;
    int g = 0;
    int b = 0;
};

struct MusicConfig {
    int mode = 13;
    int bgMode = 0;
    int sensitivity = 65;
    int bgBrightness = 25;
    bool autostart = false;
    QString app;
};

constexpr int MusicBandCount = 16;

struct MusicAnalysis {
    double level = 0;
    double rawRms = 0;
    QVector<double> bands;
};

// Analyzer shared with the prototype: one 32 ms stereo frame at 16 kHz.
MusicAnalysis analyzeMusicFrame(const QByteArray &window, int sensitivity);

// Mixes up to windowBytes from the front of every stream, zero-padding a
// stream that has not produced a full frame yet. Leftovers stay queued.
QByteArray mixMusicTick(QVector<QByteArray> *streams, int windowBytes = 2048);

class MusicRenderer {
public:
    void setCoords(const QVector<QPoint> &coords);
    void reset();
    QVector<LedColor> render(double amp, const QVector<double> &bands, const MusicConfig &config);

private:
    static constexpr int Rows = 6;
    static constexpr int Cols = 16;

    void fillBackground(LedColor grid[Rows][Cols], int bgMode, double brightness) const;
    void danceBars(LedColor grid[Rows][Cols], double c, const QVector<double> &bands, int sens);
    void pipewireDft(LedColor grid[Rows][Cols], double c, const QVector<double> &bands, int sens);
    void twoHearts(LedColor grid[Rows][Cols], double c, int sens);
    void spiralDust(LedColor grid[Rows][Cols], double c, int sens);
    void volcano(LedColor grid[Rows][Cols], double c, int sens);
    void lightArrow(LedColor grid[Rows][Cols], double c, int sens);
    void cocoonRings(LedColor grid[Rows][Cols], double c, int sens);
    void tuningFork(LedColor grid[Rows][Cols], double c, int sens);
    void fireflies(LedColor grid[Rows][Cols], double c, int sens);
    void curvedTrack(LedColor grid[Rows][Cols], double c, int sens);
    void rowWave(LedColor grid[Rows][Cols], double c, int sens);
    void curvatureSteps(LedColor grid[Rows][Cols], double c, const QVector<double> &bands, int sens);

    QVector<QPoint> m_coords;
    double m_env = 0;
    double m_phase = 0;
    double m_hueNorm = 0;
    double m_bgHue = 0;
    double m_spinDeg = 0;
    double m_fireflyPhase = 0;
    int m_peakRow[Cols] = {5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5};
    int m_peakHold[Cols] = {};
    int m_volcanoCur = 0;
    int m_volcanoVel = 0;
    int m_maxRing = 0;
    QVector<QVector<QPoint>> m_rings;
    QVector<double> m_ringHues;
};
