import QtQuick
import qs

// Sparkline of recent samples, newest at the right edge (network, GPU, …).
// Each series is { values: [numbers, oldest first], color, fill: bool }.
// Later series draw on top of earlier ones.
Rectangle {
    id: graph

    property var series: []
    property int samples: 60
    // Top of the scale. 0 scales to the largest sample shown, but never
    // below minMax, so idle noise doesn't fill the whole graph.
    property real max: 0
    property real minMax: 1

    readonly property real scaleMax: {
        if (max > 0)
            return max;
        let m = minMax;
        for (const s of series)
            for (const v of s.values)
                m = Math.max(m, v);
        return m;
    }

    radius: Theme.radius
    color: Theme.surface
    clip: true

    onSeriesChanged: canvas.requestPaint()
    onScaleMaxChanged: canvas.requestPaint()

    Canvas {
        id: canvas

        anchors.fill: parent
        anchors.topMargin: 2 // the stroke at 100% stays inside

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const step = width / Math.max(1, graph.samples - 1);
            for (const s of graph.series) {
                const vals = s.values;
                if (vals.length < 2)
                    continue;
                const x0 = width - (vals.length - 1) * step;
                const y = v => height - height * Math.min(1, v / graph.scaleMax);

                ctx.beginPath();
                ctx.moveTo(x0, y(vals[0]));
                for (let i = 1; i < vals.length; i++)
                    ctx.lineTo(x0 + i * step, y(vals[i]));

                ctx.lineJoin = "round";
                ctx.lineWidth = 1.5;
                ctx.strokeStyle = s.color;
                ctx.stroke();

                if (s.fill) {
                    ctx.lineTo(width, height);
                    ctx.lineTo(x0, height);
                    ctx.closePath();
                    ctx.fillStyle = Qt.rgba(s.color.r, s.color.g, s.color.b, 0.2);
                    ctx.fill();
                }
            }
        }
    }
}
