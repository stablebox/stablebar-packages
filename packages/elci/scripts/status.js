ObjC.import("stdlib");

function run() {
  const bar = $.getenv("BAR_SHOWS");
  const message = (text) =>
    JSON.stringify({ text: "", icon: "iphone.slash", state: "muted", tooltip: text, fields: { message: text }, lists: { phones: [], recent: [] } });

  let elci;
  try {
    elci = Application("com.dogukanozturk.ulak");
  } catch (error) {
    return message("Get Elci for Mac at elci.tolkriv.site");
  }
  // Asking an app that isn't running would open it.
  if (!elci.running()) return message("Elci isn't running");

  let status;
  try {
    status = JSON.parse(elci.status());
  } catch (error) {
    if (error.errorNumber === -1743) {
      throw new Error("Allow StableBar to control Elci in System Settings > Privacy & Security > Automation.");
    }
    return message("Update Elci to use this widget");
  }
  const phones = status.phones || [];
  if (!phones.length) return message("No phone is paired with Elci");

  const command = (action, id) =>
    /^[A-Za-z0-9_-]+$/.test(id) ? `"$PACKAGE_DIR/scripts/control.sh" ${action} ${id}` : "";
  const batteryIcon = (p) =>
    p.charging ? "battery.100percent.bolt"
      : p.battery >= 88 ? "battery.100percent"
        : p.battery >= 63 ? "battery.75percent"
          : p.battery >= 38 ? "battery.50percent"
            : p.battery >= 13 ? "battery.25percent" : "battery.0percent";
  const known = (p) => typeof p.battery === "number";

  const rows = phones.map((p) => {
    const m = p.media;
    return {
      name: p.name,
      battery: known(p) ? `${p.battery}%` : "",
      batteryIcon: known(p) ? batteryIcon(p) : "",
      ring: p.canRing ? command("ring", p.id) : "",
      ringLabel: p.canRing ? (p.ringing ? "Stop ringing" : "Ring") : "",
      ringIcon: p.ringing ? "bell.slash.fill" : "bell.and.waves.left.and.right",
      dnd: p.canDnd ? command("dnd", p.id) : "",
      dndLabel: p.canDnd ? "DND" : "",
      dndIcon: p.dnd ? "moon.fill" : "moon",
      files: p.canSendFiles ? command("files", p.id) : "",
      filesLabel: p.canSendFiles ? "Files" : "",
      filesIcon: "folder",
      title: m ? m.title : "",
      artist: m ? m.artist : "",
      previous: m && m.previous ? command("previous", p.id) : "",
      play: m ? command(m.playing ? "pause" : "play", p.id) : "",
      playIcon: m ? (m.playing ? "pause.fill" : "play.fill") : "",
      next: m && m.next ? command("next", p.id) : "",
    };
  });

  // The bar has room for one phone: the one with the least battery.
  const lowest = phones.filter(known).sort((a, b) => a.battery - b.battery)[0];
  const count = status.notifications || 0;
  // Elci sends the notifications only when its setting allows it, and never the text of one with a code.
  const line = (text) => (text || "").replace(/\s+/g, " ").trim();
  const recent = (status.recent || []).map((n) => ({
    app: n.app,
    title: line(n.title),
    text: n.code ? "One-time code" : line(n.text),
    kind: n.code ? "code" : "text",
    copy: /^[0-9a-f]+$/.test(n.id) ? `"$PACKAGE_DIR/scripts/control.sh" copy "" ${n.id}` : "",
    copyIcon: n.copied ? "checkmark" : "doc.on.doc",
    copyLabel: n.copied ? "Copied" : "Copy code",
  }));
  const low = lowest && lowest.battery < 20 && !lowest.charging;
  return JSON.stringify({
    text: "",
    icon: "iphone",
    state: low ? "warning" : undefined,
    tooltip: phones.map((p) => (known(p) ? `${p.name}: ${p.battery}%` : p.name)).join("\n"),
    fields: {
      battery: bar !== "Notifications" && lowest ? `${lowest.battery}%` : "",
      count: bar !== "Battery" && count ? String(count) : "",
      waiting: count ? String(count) : "",
      message: "",
      hint: count && !status.recent ? "To list them here, turn on “Let other apps read notifications” in Elci Settings > History." : "",
      clipboard: "Send clipboard to phone",
    },
    lists: { phones: rows, recent },
  });
}
