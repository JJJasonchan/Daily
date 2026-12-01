(() => {
    const namespace = "http://www.w3.org/2000/svg";
    const canvas = document.querySelector("svg");
    const active = new Map();
    const ringDuration = 360;
    const checkDuration = 280;
    const completedHold = 60;
    const duration = ringDuration + checkDuration + completedHold;
    let frameRequested = false;

    const emit = (type, item) => window.emitCompletion(
        item ? { type, taskID: item.taskID, commandID: item.commandID } : { type }
    );
    const element = (name, attributes) => {
        const node = document.createElementNS(namespace, name);
        for (const [key, value] of Object.entries(attributes)) node.setAttribute(key, value);
        return node;
    };
    const point = (angle, radius) => [
        14 + radius * Math.cos(angle), 14 + radius * Math.sin(angle)
    ];
    const pair = coordinates => coordinates.join(" ");
    const angle = degrees => degrees * Math.PI / 180;
    function easeInOut(value) {
        const progress = Math.max(0, Math.min(1, value));
        return progress * progress * (3 - 2 * progress);
    }

    function ringPath(progress) {
        const radius = 8.6 + 0.4 * progress;
        const start = angle(-78 - 12 * progress);
        const handle = radius * 0.5522847498;
        let path = "M " + pair(point(start, radius));
        for (let quadrant = 0; quadrant < 4; quadrant += 1) {
            const from = start + quadrant * Math.PI / 2;
            const to = from + Math.PI / 2;
            const [x1, y1] = point(from, radius);
            const [x2, y2] = point(to, radius);
            path += " C " + [
                x1 - handle * Math.sin(from), y1 + handle * Math.cos(from),
                x2 + handle * Math.sin(to), y2 - handle * Math.cos(to), x2, y2
            ].join(" ");
        }
        return path;
    }

    function stroke(role) {
        return element("path", {
            "data-role": role, pathLength: 1, "stroke-dasharray": "1 1",
            "stroke-dashoffset": 1, visibility: "hidden", fill: "none",
            "stroke-width": 1.8, "stroke-linecap": "round", "stroke-linejoin": "round"
        });
    }

    function makeAnimation(item) {
        const icon = element("svg", { viewBox: "0 0 28 28", "data-command-id": item.commandID });
        const idle = element("g", {});
        for (const [index, start] of [12, 132, 252].entries()) {
            idle.append(element("path", {
                d: "M " + pair(point(angle(start), 9)) + " A 9 9 0 0 1 " + pair(point(angle(start + 91), 9)),
                fill: "none", "stroke-width": 1.8, "stroke-linecap": "round",
                "stroke-opacity": index === 1 ? 0.38 : 1
            }));
        }
        idle.append(element("circle", { cx: 14, cy: 14, r: 3, stroke: "none" }));
        const ring = stroke("ring");
        const check = stroke("check");
        check.setAttribute("d", "M 9.5 14 L 12.25 16.75 L 18.5 10.5");
        icon.append(idle, ring, check);
        return { item, icon, idle, ring, check, start: null, finished: false };
    }

    function reveal(path, progress) {
        path.setAttribute("stroke-dashoffset", 1 - progress);
        path.setAttribute("visibility", progress > 0 ? "visible" : "hidden");
    }

    function tick(now) {
        frameRequested = false;
        for (const animation of active.values()) {
            if (animation.finished) continue;
            const { item, icon, idle, ring, check } = animation;
            const firstFrame = animation.start === null;
            if (firstFrame) animation.start = now;
            const elapsed = now - animation.start;
            const ringProgress = easeInOut(elapsed / ringDuration);
            idle.setAttribute("opacity", 1 - ringProgress);
            ring.setAttribute("d", ringPath(ringProgress));
            reveal(ring, ringProgress);
            reveal(check, easeInOut((elapsed - ringDuration) / checkDuration));
            if (firstFrame) {
                canvas.append(icon);
                emit("started", item);
            }
            if (elapsed >= duration) {
                animation.finished = true;
                emit("finished", item);
            }
        }
        requestFrame();
    }

    function requestFrame() {
        if (frameRequested || !Array.from(active.values()).some(animation => !animation.finished)) return;
        frameRequested = true;
        requestAnimationFrame(tick);
    }

    window.dailyCompletionFeedback = {
        sync(items) {
            const current = new Set(items.map(item => item.commandID));
            for (const [id, animation] of active) {
                if (current.has(id)) continue;
                animation.icon.remove();
                active.delete(id);
            }
            for (const item of items) {
                const animation = active.get(item.commandID) ?? makeAnimation(item);
                active.set(item.commandID, animation);
                for (const property of ["x", "y", "width", "height"]) {
                    animation.icon.setAttribute(property, item[property]);
                }
                animation.idle.setAttribute("stroke", item.idleTint);
                animation.idle.setAttribute("fill", item.idleTint);
                animation.ring.setAttribute("stroke", item.completionTint);
                animation.check.setAttribute("stroke", item.completionTint);
            }
            requestFrame();
        }
    };
    emit("ready");
})();
