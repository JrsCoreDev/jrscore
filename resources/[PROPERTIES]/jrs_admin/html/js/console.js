"use strict";
(() => {
  const $ = (id) => document.getElementById(id),
    el = (tag, cls, text) => {
      const n = document.createElement(tag);
      if (cls) n.className = cls;
      if (text !== undefined) n.textContent = String(text);
      return n;
    };
  const array = (v) => (Array.isArray(v) ? v : Object.values(v || {}));
  function normalize(data) {
    data.players = array(data.players);
    data.actions = array(data.actions);
    data.actions.forEach((a) => {
      a.fields = array(a.fields);
      a.fields.forEach((f) => {
        if (f.options) f.options = array(f.options);
      });
    });
    return data;
  }
  const S = {
    lang: "en",
    page: "overview",
    data: null,
    target: null,
    query: "",
    action: null,
    busy: false,
    load: 0,
  };
  const sections = [
    ["overview", "◈", (globalThis.JRS_AR.text_567544099c5ea3d6), "Overview"],
    ["players", "♙", (globalThis.JRS_AR.text_45573bc6e2307496), "Players"],
    ["inventory", "▣", (globalThis.JRS_AR.text_64f2caa15d26a574), "Inventory & economy"],
    ["self", "◇", (globalThis.JRS_AR.text_21d7fbbecddefd74), "Personal tools"],
    ["world", "⌖", (globalThis.JRS_AR.text_263c7ed81b3cf27f), "World & development"],
    ["database", "▤", (globalThis.JRS_AR.text_3f8d6450f99391b3), "Character records"],
    ["reports", "☷", (globalThis.JRS_AR.text_64a250453f6aeac0), "Reports"],
    ["server", "◎", (globalThis.JRS_AR.text_3a2e076a87d73ee9), "Server"],
    ["effects", "ϟ", (globalThis.JRS_AR.text_c25d6aba9cdf01f0), "Player effects"],
  ];
  const tr = (ar, en) => (S.lang === "ar" ? ar : en),
    label = (v) => (typeof v === "object" ? v[S.lang] || v.en || "" : v);
  const errors = {
    permission_denied: [
      (globalThis.JRS_AR.text_15f43602403849b1),
      "Core permission denied",
    ],
    protected_target: [
      (globalThis.JRS_AR.text_fcd8e0139de3bae4),
      "This player is protected by core hierarchy",
    ],
    session_expired: [
      (globalThis.JRS_AR.text_b18753a3ed8c491a),
      "Session expired. Reopen the panel",
    ],
    busy: [
      (globalThis.JRS_AR.text_818247465041607e),
      "An action is already running for this player",
    ],
    invalid_input: [(globalThis.JRS_AR.text_3edc619e8eb29004), "Check the entered values"],
    integration_unavailable: [
      (globalThis.JRS_AR.text_8844baf27fb75cd8),
      "Required integration is unavailable",
    ],
    database_starting: [(globalThis.JRS_AR.text_164f0fd92605a884), "Database is starting"],
    request_timeout: [
      (globalThis.JRS_AR.text_24f81a4ada59cd83),
      "Request timed out; verify before retrying",
    ],
    operation_timeout: [
      (globalThis.JRS_AR.text_61b1953d54113a15),
      "Operation timed out; verify before retrying",
    ],
    player_offline: [(globalThis.JRS_AR.text_f7ae9081e51fa930), "Player is offline"],
    character_unavailable: [(globalThis.JRS_AR.text_fbf9aa16140a9278), "Character unavailable"],
    operation_failed: [
      (globalThis.JRS_AR.text_499ab68fc887cf3a),
      "Action failed. Check server logs",
    ],
    inventory_not_ready: [
      (globalThis.JRS_AR.text_ca6888cad58d7cbf),
      "Inventory is not ready. Try again shortly",
    ],
    item_not_found: [
      (globalThis.JRS_AR.text_c59578f1e4c1de05),
      "This item is not in the player's inventory",
    ],
    invalid_weapon: [(globalThis.JRS_AR.text_bbb177452e982df2), "The weapon name is invalid"],
    invalid_item: [(globalThis.JRS_AR.text_c2f2333c0c39a290), "The item name is invalid"],
    character_changed: [
      (globalThis.JRS_AR.text_69d20f73cbaeb6a4),
      "The character changed. Select the player again",
    ],
    rate_limited: [
      (globalThis.JRS_AR.text_945697b0274edf92),
      "Wait a moment before sending another request",
    ],
    unknown_model: [(globalThis.JRS_AR.text_d682f680ce4503ec), "This model is unavailable"],
    no_return_position: [
      (globalThis.JRS_AR.text_7873333f78542f9f),
      "No previous position saved",
    ],
  };
  function toast(message) {
    $("toast").textContent = message;
    $("toast").hidden = false;
    clearTimeout(toast.timer);
    toast.timer = setTimeout(() => ($("toast").hidden = true), 5000);
  }
  function error(code) {
    const text = errors[code];
    if (text) return tr(...text);
    console.warn("JRS action rejected:", code);
    return tr(
      (globalThis.JRS_AR.text_e1bd8d424caf8545),
      "Unable to run the action. Check the values and player status.",
    );
  }
  async function post(route, payload) {
    const r = await fetch(`https://${GetParentResourceName()}/${route}`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload || {}),
    });
    return r.json();
  }
  async function request(method, payload) {
    const response = await post("request", { method, payload });
    if (!response.ok)
      throw new Error(error(response.error || "operation_failed"));
    return response.data;
  }
  function button(text, cls, fn) {
    const n = el("button", cls, text);
    n.type = "button";
    n.onclick = fn;
    return n;
  }
  function permitted(section) {
    if (section === "overview") return true;
    if (section === "reports") return S.data.extra.reports;
    if (section === "database")
      return (
        S.data.extra.database ||
        S.data.actions.some(
          (a) => a.section === section && S.data.capabilities[a.id],
        )
      );
    return S.data.actions.some(
      (a) => a.section === section && S.data.capabilities[a.id],
    );
  }
  function currentPlayer() {
    return S.data.players.find((p) => p.id === Number(S.target));
  }
  function visibleActions(section) {
    const q = S.query.toLowerCase();
    return S.data.actions.filter(
      (a) =>
        a.section === section &&
        S.data.capabilities[a.id] &&
        (!q || label(a.label).toLowerCase().includes(q)),
    );
  }
  function card(a) {
    const n = button("", `action-card${a.destructive ? " danger" : ""}`, () =>
      openAction(a),
    );
    n.append(
      el(
        "span",
        "action-icon",
        a.destructive
          ? "ϟ"
          : a.target === "player"
            ? "♙"
            : a.section === "world"
              ? "⌖"
              : "◇",
      ),
      el("span", "arrow", "↗"),
      el("strong", "", label(a.label)),
    );
    return n;
  }
  function heading(ar, en, count) {
    const n = el("div", "section-heading");
    n.append(el("h2", "", tr(ar, en)));
    if (count !== undefined)
      n.append(
        el("span", "", `${count} ${tr((globalThis.JRS_AR.text_ac102f4bb26d9186), "available actions")}`),
      );
    return n;
  }
  function empty(ar, en) {
    const n = el("div", "empty");
    n.append(el("b", "", "◇"), el("span", "", tr(ar, en)));
    return n;
  }
  function actions(section, container) {
    const items = visibleActions(section);
    const grid = el("div", "grid");
    items.forEach((a) => grid.append(card(a)));
    container.append(
      heading((globalThis.JRS_AR.text_3b7f389f15bf83ce), "Available actions", items.length),
      items.length
        ? grid
        : empty(
            (globalThis.JRS_AR.text_be2a5772a72e5672),
            "No matching actions or permissions",
          ),
    );
  }
  function selector(parent) {
    const select = el("select", "target-select");
    select.setAttribute("aria-label", tr((globalThis.JRS_AR.text_04ccb604a2ad0b01), "Selected player"));
    select.append(new Option(tr((globalThis.JRS_AR.text_5227313f16dbd6e5), "Select player"), ""));
    S.data.players.forEach((p) =>
      select.append(new Option(`#${p.id} · ${p.character || p.name}`, p.id)),
    );
    select.value = S.target || "";
    select.onchange = () => {
      S.target = Number(select.value) || null;
      renderContent();
    };
    parent.append(select);
  }
  function facts(p) {
    const box = el("div", "player-detail");
    box.append(
      el("h2", "", p.character || p.name),
      el("span", "detail-caption", `#${p.id} · ${p.name} · ${p.group}`),
    );
    const grid = el("div", "facts");
    [
      [tr((globalThis.JRS_AR.text_5adabcb70c6962c8), "Character"), p.characterId],
      [tr((globalThis.JRS_AR.text_204f27f89b6b3f25), "Job"), p.job || "—"],
      [tr((globalThis.JRS_AR.text_b1e0b084c07e5026), "Job grade"), p.grade ?? "—"],
      [tr((globalThis.JRS_AR.text_e9d75f622b6f803c), "Cash"), `$${Number(p.cash).toFixed(2)}`],
      [tr((globalThis.JRS_AR.text_32811214233d6e52), "Gold"), Number(p.gold).toFixed(2)],
      ["PING", `${p.ping} ms`],
    ].forEach(([k, v]) => {
      const item = el("div");
      item.append(el("small", "", k), el("b", "", v));
      grid.append(item);
    });
    box.append(grid);
    return box;
  }
  function players(container) {
    const split = el("div", "split"),
      list = el("div", "player-list"),
      detail = el("div");
    const q = S.query.toLowerCase();
    const filtered = S.data.players.filter((p) =>
      `${p.id} ${p.name} ${p.character} ${p.characterId}`
        .toLowerCase()
        .includes(q),
    );
    filtered.forEach((p) => {
      const row = button(
        "",
        `player-row${p.id === S.target ? " selected" : ""}`,
        () => {
          S.target = p.id;
          renderContent();
        },
      );
      const names = el("div");
      names.append(
        el("strong", "", p.character || p.name),
        el("small", "", `${p.name} · ${p.group}`),
      );
      row.append(
        el("span", "id", `#${p.id}`),
        names,
        el("span", "ping", `${p.ping} ms`),
      );
      list.append(row);
    });
    if (!filtered.length)
      list.append(empty((globalThis.JRS_AR.text_727251da2c1302ea), "No matching players"));
    const p = currentPlayer();
    if (p) {
      detail.append(facts(p));
      const query = S.query;
      S.query = "";
      actions("players", detail);
      S.query = query;
    } else
      detail.append(
        empty(
          (globalThis.JRS_AR.text_5f79c0a4e3476769),
          "Choose a player to view details and actions",
        ),
      );
    split.append(list, detail);
    container.append(split);
  }
  async function records(container, kind) {
    const stamp = ++S.load;
    const area = el("div", "records");
    container.append(area);
    area.append(empty((globalThis.JRS_AR.text_6a2692b3272fb2b6), "Loading records..."));
    try {
      const data = array(await request(kind));
      if (
        stamp !== S.load ||
        S.page !== (kind === "reports" ? "reports" : "database")
      )
        return;
      area.replaceChildren();
      if (!data.length) {
        area.append(empty((globalThis.JRS_AR.text_6db2fc201feda019), "No records"));
        return;
      }
      for (const row of data) {
        const n = el("article", "record"),
          body = el("div");
        body.append(
          el(
            "strong",
            "",
            kind === "reports"
              ? `#${row.id} · ${row.player_name}`
              : row.identifier,
          ),
          el("p", "", kind === "reports" ? row.message : row.reason),
          el(
            "small",
            "",
            kind === "reports"
              ? `${tr((globalThis.JRS_AR.text_5adabcb70c6962c8), "Character")} #${row.character_id} · ${row.status}`
              : row.expires_at === 0
                ? tr((globalThis.JRS_AR.text_583d68b1420f300f), "Permanent")
                : new Date(Number(row.expires_at) * 1000).toLocaleString(),
          ),
        );
        n.append(body);
        if (kind === "reports" && row.status === "open")
          n.append(
            button(
              tr((globalThis.JRS_AR.text_f09c083064bed30c), "Close report"),
              "secondary",
              async () => {
                try {
                  await request("close_report", { id: row.id });
                  records(container, "reports");
                  area.remove();
                } catch (e) {
                  toast(e.message);
                }
              },
            ),
          );
        area.append(n);
      }
    } catch (e) {
      if (stamp === S.load) {
        area.replaceChildren(empty(e.message, e.message));
      }
    }
  }
  function database(container) {
    if (S.data.extra.database) {
      const form = el("form", "record-search"),
        input = el("input");
      input.placeholder = tr((globalThis.JRS_AR.text_25938d0930c60bde), "Character name or ID");
      input.required = true;
      input.maxLength = 80;
      const submit = el("button", "primary", tr((globalThis.JRS_AR.text_d0f6edcf6d6579c3), "Search"));
      submit.type = "submit";
      form.append(input, submit);
      const results = el("div", "records");
      form.onsubmit = async (e) => {
        e.preventDefault();
        submit.disabled = true;
        try {
          const rows = array(
            await request("characters", { search: input.value }),
          );
          results.replaceChildren();
          rows.forEach((p) => {
            const n = el("div", "record"),
              body = el("div");
            body.append(
              el(
                "strong",
                "",
                `#${p.characterId} · ${p.firstname} ${p.lastname}`,
              ),
              el(
                "p",
                "",
                `${p.job || "—"} · $${Number(p.money).toFixed(2)} · ${Number(p.gold).toFixed(2)} ${tr((globalThis.JRS_AR.text_e874113df3918a5b), "gold")}`,
              ),
            );
            n.append(body);
            results.append(n);
          });
          if (!rows.length)
            results.append(empty((globalThis.JRS_AR.text_2d8a461130e06371), "No results"));
        } catch (err) {
          toast(err.message);
        } finally {
          submit.disabled = false;
        }
      };
      container.append(form, results);
    }
    actions("database", container);
    if (S.data.extra.bans) {
      container.append(heading((globalThis.JRS_AR.text_4a4da454f8d846a7), "Active bans"));
      records(container, "bans");
    }
  }
  function renderContent() {
    S.load++;
    const c = $("content");
    c.replaceChildren();
    if (S.page === "overview") {
      const hero = el("div", "player-detail");
      hero.append(
        el("span", "eyebrow", "WELCOME TO THE CONTROL ROOM"),
        el(
          "h2",
          "",
          tr((globalThis.JRS_AR.text_b94bf14d7be07538), "Your server. One workspace."),
        ),
        el(
          "p",
          "detail-caption",
          tr(
            (globalThis.JRS_AR.text_f22188cbace99f49),
            "Choose a section or open a player profile to manage them.",
          ),
        ),
      );
      c.append(hero);
      const grid = el("div", "grid");
      sections
        .filter(([id]) => id !== "overview" && permitted(id))
        .forEach(([id, icon, ar, en]) => {
          const n = button("", "action-card", () => {
            S.page = id;
            S.query = "";
            $("search").value = "";
            render();
          });
          n.append(
            el("span", "action-icon", icon),
            el("strong", "", tr(ar, en)),
            el("span", "arrow", "↗"),
          );
          grid.append(n);
        });
      c.append(heading((globalThis.JRS_AR.text_e2e246ffadc43087), "Quick access"), grid);
    } else if (S.page === "players") players(c);
    else if (S.page === "reports") records(c, "reports");
    else if (S.page === "database") database(c);
    else {
      if (["inventory", "effects"].includes(S.page)) {
        selector(c);
        const p = currentPlayer();
        if (p) c.append(facts(p));
        else {
          c.append(
            empty(
              (globalThis.JRS_AR.text_fb0d6a220c0fe517),
              "Select a player to run actions",
            ),
          );
          return;
        }
      }
      actions(S.page, c);
    }
  }
  function render() {
    if (!S.data) return;
    document.documentElement.lang = S.lang;
    document.documentElement.dir = S.lang === "ar" ? "rtl" : "ltr";
    $("navLabel").textContent = tr((globalThis.JRS_AR.text_b4036e60da939e43), "WORKSPACE");
    $("search").placeholder = tr(
      (globalThis.JRS_AR.text_41b2af7d1657ed9a),
      "Search players or actions...",
    );
    $("secure").textContent = tr(
      (globalThis.JRS_AR.text_fd70fbd73465d388),
      "● CORE AUTHORIZATION",
    );
    $("footerText").textContent = tr(
      (globalThis.JRS_AR.text_6c1e8603f19f2e03),
      "UNIFIED ADMINISTRATION",
    );
    $("staffName").textContent = S.data.staff.character || S.data.staff.name;
    $("staffRole").textContent = S.data.staff.group.toUpperCase();
    const nav = $("nav");
    nav.replaceChildren();
    sections
      .filter(([id]) => permitted(id))
      .forEach(([id, icon, ar, en]) => {
        const n = button("", id === S.page ? "active" : "", () => {
          S.page = id;
          S.query = "";
          $("search").value = "";
          render();
        });
        n.append(el("span", "icon", icon), el("span", "", tr(ar, en)));
        nav.append(n);
      });
    if (!permitted(S.page)) S.page = "overview";
    const section = sections.find(([id]) => id === S.page);
    $("pageTitle").textContent = tr(section[2], section[3]);
    $("stats").replaceChildren();
    [
      [
        tr((globalThis.JRS_AR.text_e762383a4e3b1f7d), "ONLINE PLAYERS"),
        S.data.players.length,
        tr((globalThis.JRS_AR.text_b2c6da31e2e46e6b), "PLAYERS"),
      ],
      [
        tr((globalThis.JRS_AR.text_da44a7c69db43c8f), "AUTHORIZED ACTIONS"),
        Object.values(S.data.capabilities).filter(Boolean).length,
        tr((globalThis.JRS_AR.text_8b2c85333b99ffcd), "ACTIONS"),
      ],
      [
        tr((globalThis.JRS_AR.text_6d252a020fc6d7d1), "YOUR ROLE"),
        S.data.staff.group.toUpperCase(),
        "JRS CORE",
      ],
    ].forEach(([name, value, unit]) => {
      const n = el("div", "stat"),
        v = el("b", "", value);
      v.append(el("span", "unit", unit));
      n.append(el("small", "", name), v);
      $("stats").append(n);
    });
    renderContent();
  }
  function openAction(a) {
    if (a.target === "player" && !currentPlayer())
      return toast(tr((globalThis.JRS_AR.text_a436fa2425c5fe14), "Select a player first"));
    S.action = a;
    $("actionTitle").textContent = label(a.label);
    $("actionTarget").textContent =
      a.target === "player"
        ? `#${S.target} · ${currentPlayer().character}`
        : tr(
            (globalThis.JRS_AR.text_9e2c6dfd050f0a68),
            "Core-authorized administration action",
          );
    $("fields").replaceChildren();
    for (const f of a.fields) {
      const field = el("label", "field");
      field.append(el("span", "", label(f.label)));
      let input;
      if (f.kind === "select" || f.kind === "group") {
        input = el("select");
        const options =
          f.kind === "group"
            ? Object.keys(S.data.policy.groups).map((value) => ({
                value,
                label: value,
              }))
            : f.options;
        options.forEach((o) =>
          input.append(new Option(label(o.label), o.value)),
        );
      } else {
        input = el("input");
        input.type = f.kind === "number" ? "number" : "text";
        if (f.min !== undefined) input.min = f.min;
        if (f.max !== undefined) {
          if (f.kind === "number") input.max = f.max;
          else input.maxLength = f.max;
        }
        if (f.kind === "number") input.step = f.integer ? "1" : "any";
        input.autocomplete = "off";
      }
      input.name = f.id;
      input.required = true;
      field.append(input);
      $("fields").append(field);
      if (f.id === "model") {
        const list = el("datalist");
        list.id = "catalogList";
        field.append(list);
        input.setAttribute("list", list.id);
        input.addEventListener("input", () => {
          clearTimeout(input.timer);
          input.timer = setTimeout(async () => {
            try {
              const r = await post("catalog", {
                kind: a.id === "spawn_prop" ? "props" : "peds",
                search: input.value,
              });
              list.replaceChildren();
              (r.data || [])
                .slice(0, 50)
                .forEach((value) => list.append(new Option(value, value)));
            } catch {}
          }, 180);
        });
      }
    }
    $("dangerNote").hidden = !a.destructive;
    $("dangerNote").textContent = tr(
      (globalThis.JRS_AR.text_788a7651c6f2dfdf),
      "This action can remove data or affect a player. Verify the target and values before continuing.",
    );
    $("cancelAction").textContent = tr((globalThis.JRS_AR.text_9a30dc2a96b897ab), "Cancel");
    $("submitAction").textContent = a.destructive
      ? tr((globalThis.JRS_AR.text_84fce1c770e4c807), "Confirm action")
      : tr((globalThis.JRS_AR.text_5087e935ba1576b2), "Run action");
    $("submitAction").disabled = false;
    $("actionDialog").showModal();
  }
  $("actionForm").onsubmit = async (e) => {
    e.preventDefault();
    if (S.busy) return;
    S.busy = true;
    $("submitAction").disabled = true;
    const a = S.action,
      values = Object.fromEntries(new FormData(e.target));
    a.fields
      .filter((f) => f.kind === "number")
      .forEach((f) => (values[f.id] = Number(values[f.id])));
    try {
      await request("action", { id: a.id, target: S.target, values });
      $("actionDialog").close();
      toast(
        tr((globalThis.JRS_AR.text_3e66fc0e1d47f6c3), "Action submitted to the system"),
      );
      if (S.data) {
        const data = await request("refresh");
        S.data = normalize({ ...S.data, ...data });
        render();
      }
    } catch (err) {
      toast(err.message);
    } finally {
      S.busy = false;
      $("submitAction").disabled = false;
    }
  };
  $("cancelAction").onclick = $("cancelX").onclick = () =>
    $("actionDialog").close();
  $("search").oninput = (e) => {
    S.query = e.target.value;
    renderContent();
  };
  $("refresh").onclick = async () => {
    const b = $("refresh");
    b.disabled = true;
    try {
      S.data = normalize({ ...S.data, ...(await request("refresh")) });
      render();
    } catch (e) {
      toast(e.message);
    } finally {
      b.disabled = false;
    }
  };
  function close() {
    post("close").catch(() => {});
    $("console").hidden = true;
    $("actionDialog").close();
    S.load++;
  }
  $("close").onclick = close;
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && !$("actionDialog").open) close();
  });
  function applyLanguage(language) {
    const next = language === "ar" ? "ar" : "en";
    if (next === S.lang) return;
    S.lang = next;
    render();
    if ($("actionDialog").open && S.action) {
      const values = new FormData($("actionForm"));
      openAction(S.action);
      for (const [name, value] of values) {
        const input = $("actionForm").elements.namedItem(name);
        if (input) input.value = value;
      }
      $("submitAction").disabled = S.busy;
    }
  }
  window.addEventListener("message", (e) => {
    const m = e.data;
    if (m.type === "language") {
      applyLanguage(m.language);
    } else if (m.type === "open") {
      S.lang = m.language === "ar" ? "ar" : "en";
      S.data = normalize(m.data);
      S.target = null;
      S.page = "overview";
      S.query = "";
      $("search").value = "";
      $("console").hidden = false;
      render();
    } else if (m.type === "close") {
      $("console").hidden = true;
      $("actionDialog").close();
      S.load++;
    } else if (m.type === "coords") {
      $("coordinates").hidden = !m.text;
      $("coordinates").textContent = m.text || "";
    }
  });
})();
