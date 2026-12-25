const $ = (id) => document.getElementById(id);
const saved = await chrome.storage.local.get(["key", "about"]);
$("key").value = saved.key ?? "";
$("about").value = saved.about ?? "";
$("form").onsubmit = async (e) => {
  e.preventDefault();
  await chrome.storage.local.set({ key: $("key").value.trim(), about: $("about").value.trim().slice(0, 3000) });
  $("saved").textContent = "Saved. Click the Unstuck icon to open the side panel.";
};
$("allow").onclick = async () => {
  try {
    (await navigator.mediaDevices.getUserMedia({ audio: true })).getTracks().forEach((t) => t.stop());
    $("micstate").textContent = "Microphone is on. Go back to your page.";
  } catch { $("micstate").textContent = "Still blocked. Allow the microphone from the icon in the address bar."; }
};
