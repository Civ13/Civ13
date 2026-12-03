/* The station clock is in server deciseconds. The browser owns media I/O. */
(function () {
    "use strict";
    var body = document.body;
    var session = body.getAttribute("data-session");
    var origin = /^https:\/\/([a-z0-9.-]{1,152})$/.exec(body.getAttribute("data-origin") || "");
    var host = origin && origin[1];
    var audio = document.getElementById("radio-audio");
    var status = document.getElementById("radio-status");
    var playButton = document.getElementById("radio-play");
    var volume = document.getElementById("radio-volume");
    var stopButton = document.getElementById("radio-stop");
    var packet;
    var receiptTime;
    var gain = 1;
    var lastRevision = 0;
    var track;
    var source = "";
    var enabled = false;
    var closed = false;
    var pendingSeek = false;
    var complete = false;
    var playPending = false;
    var corrections = 0;
    var lastCorrection = 0;
    var startTimer;
    var leaseTimer;
    var loadSerial = 0;

    function clock() {
        return window.performance && window.performance.now ? window.performance.now() : Date.now();
    }

    function sendTopic(query) {
        window.location.href = "byond://?src=" + encodeURIComponent(session) + "&" + query;
    }

    function position() {
        return (packet.now - track.start) / 10 + (clock() - receiptTime) / 1000;
    }

    function unload() {
        clearTimeout(startTimer);
        loadSerial += 1;
        playPending = false;
        pendingSeek = false;
        if (source) {
            source = "";
            audio.pause();
            audio.removeAttribute("src");
            audio.load();
        }
    }

    function stop(message) {
        unload();
        clearTimeout(leaseTimer);
        track = null;
        status.textContent = message;
    }

    function playRejected(serial) {
        if (serial === loadSerial && !closed && track && source) {
            playPending = false;
            pendingSeek = true;
            status.textContent = "Press Play to allow audio.";
        }
    }

    function playWhenReady() {
        clearTimeout(startTimer);
        if (!enabled || closed || !track || !source || complete || !audio.volume) return;
        var elapsed = position();
        if (elapsed >= track.duration / 10) {
            complete = true;
            unload();
            status.textContent = "The track ended.";
            return;
        }
        if (elapsed < 0) {
            startTimer = setTimeout(playWhenReady, Math.ceil(-elapsed * 1000));
            return;
        }
        if (audio.readyState < 1 || audio.currentSrc !== source) return;
        if (pendingSeek) {
            try {
                audio.currentTime = elapsed;
            } catch (error) {
                status.textContent = "This browser could not seek to the broadcast.";
                return;
            }
            pendingSeek = false;
        }
        if (playPending || !audio.paused) return;
        var serial = loadSerial;
        try {
            playPending = true;
            var result = audio.play();
            if (result && typeof result.then === "function") {
                result.then(function () {
                    if (serial === loadSerial) playPending = false;
                }, function () {
                    playRejected(serial);
                });
            } else {
                playPending = false;
            }
        } catch (error) {
            playRejected(serial);
        }
    }

    function syncAudio() {
        if (!track || !enabled || !audio.volume || complete || closed) return;
        if (position() >= track.duration / 10) {
            complete = true;
            unload();
            status.textContent = "The track ended.";
            return;
        }
        if (!source) {
            source = "https://" + host + "/civ13-radio/" + encodeURIComponent(track.id) + ".mp3";
            pendingSeek = true;
            audio.preload = "metadata";
            audio.src = source;
            status.textContent = "Loading " + track.title + "…";
        }
        playWhenReady();
    }

    window.receiveRadioMusic = function (serialized) {
        if (closed) return;
        var message;
        try {
            message = JSON.parse(serialized);
        } catch (error) {
            return;
        }
        if (!message || message.session !== session ||
            typeof message.revision !== "number" || !isFinite(message.revision) || message.revision <= lastRevision ||
            typeof message.now !== "number" || !isFinite(message.now) ||
            typeof message.gain !== "number" || !isFinite(message.gain) ||
            message.gain < 0 || message.gain > 100) return;
        var next = message.track;
        if (next !== null &&
            (!next || typeof next.id !== "string" || !/^[a-z0-9][a-z0-9_-]{0,31}$/.test(next.id) ||
             typeof next.title !== "string" || next.title.length > 80 ||
             typeof next.sequence !== "number" || !isFinite(next.sequence) || next.sequence < 1 ||
             typeof next.start !== "number" || !isFinite(next.start) ||
             typeof next.duration !== "number" || !isFinite(next.duration) || next.duration < 30 || next.duration > 9000)) return;

        lastRevision = message.revision;
        packet = message;
        receiptTime = clock();
        clearTimeout(leaseTimer);
        if (!next) {
            stop("Waiting for music on this receiver.");
            return;
        }
        var sameTrack = track && next.sequence === track.sequence;
        if (!sameTrack) {
            unload();
            complete = false;
            corrections = 0;
            lastCorrection = receiptTime;
        }
        track = next;
        gain = message.gain / 100;
        audio.volume = Number(volume.value) / 100 * gain;
        // Expire locally even if the game stops sending updates. A healthy
        // player receives a small clock update every 15 seconds.
        leaseTimer = setTimeout(function () {
            stop("The broadcast ended or lost its connection.");
        }, Math.min(45000, Math.max(0, (track.start + track.duration - message.now) * 100)));
        if (!enabled) {
            status.textContent = track.title + " is on air. Enable playback to listen.";
            return;
        }
        if (sameTrack) {
            // At most two corrections per track, spaced by 30 seconds. Small
            // clock differences do not interrupt playback.
            var elapsed = position();
            if (source && !pendingSeek && !audio.paused && !audio.seeking &&
                corrections < 2 && receiptTime - lastCorrection >= 30000 &&
                elapsed >= 0 && elapsed < track.duration / 10 &&
                Math.abs(elapsed - audio.currentTime) > 1) {
                corrections += 1;
                lastCorrection = receiptTime;
                try {
                    audio.currentTime = elapsed;
                } catch (error) {
                    // Leave the current audio running if seeking is unavailable.
                }
            }
            return;
        }
        syncAudio();
    };

    function setVolume() {
        audio.volume = Number(volume.value) / 100 * gain;
        if (!audio.volume) {
            unload();
            status.textContent = "Radio muted.";
        } else {
            syncAudio();
        }
    }

    playButton.onclick = function () {
        enabled = true;
        playButton.textContent = "Play";
        if (track) syncAudio();
        else status.textContent = "Playback enabled. Waiting for music on this receiver.";
    };
    volume.onchange = setVolume;
    audio.onloadedmetadata = playWhenReady;
    audio.onplaying = function () {
        if (track && source) status.textContent = "Playing " + track.title;
    };
    audio.onended = function () {
        if (!source) return;
        complete = true;
        unload();
        status.textContent = "The track ended.";
    };
    audio.onerror = function () {
        if (!source) return;
        unload();
        status.textContent = "This browser could not load the approved MP3. Press Play to retry.";
    };
    stopButton.onclick = function () {
        closed = true;
        stop("Radio off.");
        sendTopic("close=1");
    };
    window.addEventListener("pagehide", function () {
        closed = true;
        stop("Radio off.");
    });
    if (!host) {
        status.textContent = "This receiver has no approved HTTPS media origin.";
        playButton.disabled = true;
        return;
    }
    if (!audio.canPlayType || !audio.canPlayType("audio/mpeg")) {
        status.textContent = "This browser does not support MP3 playback.";
        playButton.disabled = true;
        return;
    }
    setVolume();
    sendTopic("radio_music_ready=1");
}());
