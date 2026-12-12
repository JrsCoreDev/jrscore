"use strict";
(() => {
  const $ = (id) => document.getElementById(id),
    node = (tag, cls, text) => {
      const n = document.createElement(tag);
      if (cls) n.className = cls;
      if (text !== undefined) n.textContent = text;
      return n;
    };
  const S = {
    lang: "en",
    page: "overview",
    data: null,
    busy: false,
    mode: "deposit",
    pending: null,
    epoch: 0,
    uncertain: false,
  };
  const tr = (ar, en) => (S.lang === "ar" ? ar : en),
    money = (n) => Number(n || 0).toFixed(2),
    list = (v) => (Array.isArray(v) ? v : Object.values(v || {}));
  const tabs = [
    ["overview", "◈", (globalThis.JRS_AR.text_567544099c5ea3d6), "Overview"],
    ["money", "$", (globalThis.JRS_AR.text_27dd6ab295f26129), "Cash account"],
    ["gold", "◉", (globalThis.JRS_AR.text_7a81241774f9908b), "Gold account"],
    ["transfer", "⇄", (globalThis.JRS_AR.text_f3c86b945ac77d03), "Branch transfers"],
    ["vault", "▣", (globalThis.JRS_AR.text_e0f205b6a3183783), "Personal vault"],
    ["history", "▤", (globalThis.JRS_AR.text_f8d1be50b2735c55), "Activity"],
  ];
  const errors = {
    invalid_amount: [
      (globalThis.JRS_AR.text_89bcde78d6492e2c),
      "Enter a positive amount with up to two decimal places",
    ],
    insufficient_wallet: [
      (globalThis.JRS_AR.text_64ad8cbda10fe5eb),
      "Insufficient wallet balance",
    ],
    insufficient_bank: [
      (globalThis.JRS_AR.text_8faee61feb405dcc),
      "Insufficient account funds or destination balance limit reached",
    ],
    balance_limit: [
      (globalThis.JRS_AR.text_89162c632c2fa862),
      "Account balance limit reached",
    ],
    max_slots: [
      (globalThis.JRS_AR.text_3342a38aea7ad028),
      "Vault capacity limit exceeded",
    ],
    closed: [(globalThis.JRS_AR.text_8e0d8e70c2e02cd8), "The bank is currently closed"],
    too_far: [(globalThis.JRS_AR.text_0aae57dbbb408665), "Move closer to the bank"],
    busy: [
      (globalThis.JRS_AR.text_6ff43ce6ad1d6e99),
      "An operation is in progress. Please wait",
    ],
    session_expired: [
      (globalThis.JRS_AR.text_0d95200e3b79a920),
      "Session expired. Reopen the bank",
    ],
    character_unavailable: [
      (globalThis.JRS_AR.text_1a6e6e4fcfae46d7),
      "Character unavailable. Reopen the bank",
    ],
    unavailable: [
      (globalThis.JRS_AR.text_2ad6161965484ab3),
      "This service is unavailable at this branch",
    ],
    not_ready: [
      (globalThis.JRS_AR.text_0aa109d25d03c816),
      "Bank unavailable. Contact server staff",
    ],
    operation_review: [
      (globalThis.JRS_AR.text_2e1c1d2985ec152d),
      "Operation could not be confirmed. Refresh and contact staff before paying again",
    ],
    request_timeout: [
      (globalThis.JRS_AR.text_fe61f9e004190cc8),
      "Response delayed. Refresh balances before retrying",
    ],
  };
  function toast(text) {
    $("toast").textContent = text;
    $("toast").hidden = false;
    clearTimeout(S.toastTimer);
    S.toastTimer = setTimeout(() => ($("toast").hidden = true), 6500);
  }
  async function post(method, payload = {}) {
    const r = await fetch(`https://${GetParentResourceName()}/request`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ method, payload }),
    });
    const result = await r.json();
    if (!result.ok) {
      const e = new Error(
        tr(...(errors[result.error] || [(globalThis.JRS_AR.text_0c69defb52883203), "Request failed"])),
      );
      e.code = result.error;
      throw e;
    }
    return result.data;
  }
  function enabled(page) {
    return page !== "gold" || S.data.goldEnabled;
  }
  function visible(page) {
    if (page === "vault") return S.data.vaultEnabled;
    if (page === "transfer") return S.data.transferEnabled;
    return enabled(page);
  }
  function button(text, cls, fn) {
    const b = node("button", cls, text);
    b.type = "button";
    b.onclick = fn;
    return b;
  }
  function go(page) {
    if (S.busy) return;
    S.page = page;
    S.mode = "deposit";
    render();
  }
  function applyData(data) {
    S.data = { ...S.data, ...data };
    S.data.accounts = list(S.data.accounts);
    S.data.history = list(S.data.history);
  }
  function caption(ar, en) {
    return node("p", "bank-caption", tr(ar, en));
  }
  function detail(parent, name, value) {
    const d = node("div", "bank-detail");
    d.append(node("span", "", name), node("b", "", value));
    parent.append(d);
  }
  function sheet(title) {
    const p = node("section", "bank-sheet");
    p.append(node("h2", "", title));
    return p;
  }
  function field(parent, title, id, type = "number") {
    const l = node("label", "field"),
      span = node("span", "", title),
      input = node(type === "select" ? "select" : "input");
    input.id = id;
    if (type !== "select") {
      input.type = type;
      input.min = "0.01";
      input.step = "0.01";
      input.max = String(S.data.maxAmount || 10000000);
      input.required = true;
      input.inputMode = "decimal";
      input.autocomplete = "off";
    }
    l.append(span, input);
    parent.append(l);
    return input;
  }
  function rowAmount(value, currency) {
    return `${currency === "gold" ? "G" : "$"} ${money(value)}`;
  }
  function actionTitle(action) {
    return (
      {
        deposit: tr((globalThis.JRS_AR.text_9da2b774a2df0744), "Deposit"),
        withdraw: tr((globalThis.JRS_AR.text_c968c4f058f32ff2), "Withdraw"),
        transfer: tr((globalThis.JRS_AR.text_4f0356aad0015c4e), "Transfer"),
        upgrade: tr((globalThis.JRS_AR.text_a64330ec3d7e441c), "Vault upgrade"),
      }[action] || action
    );
  }
  function render() {
    if (!S.data) return;
    const d = S.data;
    document.documentElement.lang = S.lang;
    document.documentElement.dir = S.lang === "ar" ? "rtl" : "ltr";
    if (!visible(S.page)) S.page = "overview";
    $("brandSubtitle").textContent = tr(
      (globalThis.JRS_AR.text_866ada87c3c303af),
      "ACCOUNTS & PERSONAL VAULTS",
    );
    $("navLabel").textContent = tr((globalThis.JRS_AR.text_53d5e8bcd32903b8), "BANK SERVICES");
    $("footerText").textContent = tr((globalThis.JRS_AR.text_413a7b68e5b021c0), "BANK SERVICES");
    $("customer").textContent = d.character;
    $("branchLabel").textContent = d.branch;
    $("branchTitle").textContent = d.title;
    $("serviceLabel").textContent = tr(
      (globalThis.JRS_AR.text_d1e5a31add4ec3d6),
      "● CHARACTER ACCOUNT",
    );
    $("refresh").title = tr((globalThis.JRS_AR.text_fc6297d71ae789eb), "Refresh balances");
    $("close").title = tr((globalThis.JRS_AR.text_ca90c297b099ab59), "Close");
    $("pageTitle").textContent = tr(
      ...tabs.find((t) => t[0] === S.page).slice(2),
    );
    $("nav").replaceChildren();
    for (const [id, icon, ar, en] of tabs) {
      if (!visible(id)) continue;
      const b = button("", id === S.page ? "active" : "", () => go(id));
      b.append(node("span", "icon", icon), node("span", "", tr(ar, en)));
      b.disabled = S.busy;
      $("nav").append(b);
    }
    $("stats").replaceChildren();
    for (const [title, value, unit] of [
      [tr((globalThis.JRS_AR.text_99376192028ae6b1), "BANK CASH"), money(d.account.money), "$"],
      [
        tr((globalThis.JRS_AR.text_11f6bcf77f6b2700), "BANK GOLD"),
        d.goldEnabled ? money(d.account.gold) : "—",
        "G",
      ],
      [tr((globalThis.JRS_AR.text_69cb4d811aea9f02), "WALLET"), money(d.cash), "$"],
    ]) {
      const p = node("div", "stat"),
        b = node("b", "", value);
      b.append(node("span", "unit", unit));
      p.append(node("small", "", title), b);
      $("stats").append(p);
    }
    $("content").replaceChildren();
    if (S.page === "overview") overview();
    else if (S.page === "history") history();
    else if (S.page === "vault") vault();
    else bankingForm();
    $("refresh").disabled = S.busy;
  }
  function overview() {
    const d = S.data,
      w = node("section", "bank-welcome");
    w.append(
      node("span", "eyebrow", tr((globalThis.JRS_AR.text_d00685236afdef58), "BANKING SERVICES")),
      node("h2", "", tr((globalThis.JRS_AR.text_6d4c2b455159e46d), "Welcome, ") + d.character),
      node(
        "p",
        "",
        tr(
          (globalThis.JRS_AR.text_9b017707ef090366),
          "Your money, gold and personal vault in one place. Choose a service to manage this branch account.",
        ),
      ),
    );
    $("content").append(w);
    const grid = node("div", "bank-actions");
    for (const [id, icon, ar, en] of tabs.slice(1)) {
      if (!visible(id)) continue;
      const b = button("", "bank-card", () => go(id));
      b.append(
        node("span", "pictogram", icon),
        node("strong", "", tr(ar, en)),
        node(
          "small",
          "",
          id === "transfer"
            ? tr((globalThis.JRS_AR.text_bfc57e052b993f82), "Transfer fee: ") +
                (d.feeRate * 100).toFixed(1) +
                "%"
            : id === "vault"
              ? `${d.account.invspace} / ${d.maxSlots} ` + tr((globalThis.JRS_AR.text_7149268ebc67148b), "slots")
              : tr((globalThis.JRS_AR.text_137b0c7fabf9d101), "View details and services"),
        ),
      );
      grid.append(b);
    }
    $("content").append(grid);
  }
  function bankingForm() {
    const d = S.data,
      isTransfer = S.page === "transfer",
      currency = S.page === "gold" ? "gold" : "money",
      split = node("div", "bank-split"),
      form = node("form", "bank-sheet");
    form.append(
      node(
        "h2",
        "",
        isTransfer
          ? tr(
              (globalThis.JRS_AR.text_e83300c37d079fc7),
              "Transfer to your other branch account",
            )
          : tr((globalThis.JRS_AR.text_10e8f7ed172ab71d), "Manage balance"),
      ),
    );
    if (!isTransfer) {
      const choices = node("div", "bank-choice");
      for (const mode of ["deposit", "withdraw"])
        choices.append(
          button(actionTitle(mode), S.mode === mode ? "active" : "", () => {
            S.mode = mode;
            render();
          }),
        );
      form.append(choices);
    }
    let destination;
    if (isTransfer) {
      destination = field(
        form,
        tr((globalThis.JRS_AR.text_0e80852f37601966), "Destination branch"),
        "destination",
        "select",
      );
      for (const name of Object.keys(d.branches || {})) {
        if (name !== d.branch)
          destination.append(new Option(d.branches[name], name));
      }
      form.append(
        caption(
          (globalThis.JRS_AR.text_3d54cdbdce2a5308),
          "Transfers are between your own accounts. Fees are deducted from the transferred amount.",
        ),
      );
    }
    const amount = field(form, tr((globalThis.JRS_AR.text_1cd480f91b249766), "Amount"), "amount");
    amount.placeholder = "0.00";
    const estimate = node("p", "bank-caption");
    if (isTransfer) {
      form.append(estimate);
      amount.oninput = () =>
        (estimate.textContent =
          tr((globalThis.JRS_AR.text_3b525cabc4d9958c), "Received after fee: ") +
          rowAmount(
            Math.floor(
              Number(amount.value || 0) * (1 - d.feeRate) * 100 + 0.00001,
            ) / 100,
            "money",
          ));
    }
    const submit = node(
      "button",
      "primary bank-submit",
      tr((globalThis.JRS_AR.text_322b7b613468d0ed), "Continue"),
    );
    submit.type = "submit";
    submit.disabled =
      S.busy || S.uncertain || (isTransfer && !destination.options.length);
    form.append(submit);
    form.onsubmit = (e) => {
      e.preventDefault();
      confirm({
        action: isTransfer ? "transfer" : S.mode,
        currency,
        amount: amount.value,
        ...(isTransfer ? { destination: destination.value } : {}),
      });
    };
    const info = sheet(tr((globalThis.JRS_AR.text_91a1d9d455554ec0), "Account details"));
    info.append(
      node(
        "small",
        "",
        currency === "gold"
          ? tr((globalThis.JRS_AR.text_11f6bcf77f6b2700), "BANK GOLD")
          : tr((globalThis.JRS_AR.text_482637314d53ee17), "BRANCH BALANCE"),
      ),
      node("b", "bank-number", rowAmount(d.account[currency], currency)),
    );
    detail(
      info,
      tr((globalThis.JRS_AR.text_69cb4d811aea9f02), "Wallet"),
      rowAmount(currency === "gold" ? d.walletGold : d.cash, currency),
    );
    detail(info, tr((globalThis.JRS_AR.text_8a706d30e0edb635), "Branch"), d.title);
    if (isTransfer)
      detail(
        info,
        tr((globalThis.JRS_AR.text_c6ac388238c37907), "Transfer fee"),
        (d.feeRate * 100).toFixed(1) + "%",
      );
    info.append(
      caption(
        (globalThis.JRS_AR.text_8196be5267cfa05c),
        "Balances update after the bank confirms the transaction.",
      ),
    );
    split.append(form, info);
    $("content").append(split);
  }
  function vault() {
    const d = S.data,
      split = node("div", "bank-split"),
      info = sheet(tr((globalThis.JRS_AR.text_745ea44aee4af801), "Your personal vault"));
    info.append(
      node("b", "bank-number", `${d.account.invspace} / ${d.maxSlots}`),
    );
    const meter = node("progress", "bank-meter");
    meter.max = d.maxSlots;
    meter.value = d.account.invspace;
    info.append(
      meter,
      caption(
        (globalThis.JRS_AR.text_e23260b46ebaea12),
        "This vault belongs to your character at this branch.",
      ),
    );
    const open = button(
      tr((globalThis.JRS_AR.text_85e68558a68dedbd), "Open vault"),
      "primary bank-submit",
      async () => {
        if (S.busy) return;
        S.busy = true;
        open.disabled = true;
        try {
          await post("vault");
          hide();
        } catch (e) {
          toast(e.message);
        } finally {
          S.busy = false;
          open.disabled = false;
        }
      },
    );
    info.append(open);
    split.append(info);
    const form = node("form", "bank-sheet");
    form.append(node("h2", "", tr((globalThis.JRS_AR.text_a64330ec3d7e441c), "Expand vault")));
    if (d.upgradeEnabled) {
      detail(
        form,
        tr((globalThis.JRS_AR.text_9870323369ed2239), "Price per slot"),
        rowAmount(d.slotPrice, "money"),
      );
      const amount = field(
        form,
        tr((globalThis.JRS_AR.text_cb30738f9560fbb0), "Additional slots"),
        "amount",
      );
      amount.min = "1";
      amount.step = "1";
      amount.max = Math.max(0, d.maxSlots - d.account.invspace);
      amount.inputMode = "numeric";
      const cost = node("p", "bank-caption");
      form.append(cost);
      amount.oninput = () =>
        (cost.textContent =
          tr((globalThis.JRS_AR.text_48ea9b64afcb6cab), "Cost: ") +
          rowAmount(Number(amount.value || 0) * d.slotPrice, "money"));
      const b = node(
        "button",
        "primary bank-submit",
        tr((globalThis.JRS_AR.text_9b37680b5c1d8423), "Buy capacity"),
      );
      b.type = "submit";
      b.disabled = S.busy || S.uncertain || d.account.invspace >= d.maxSlots;
      form.append(b);
      form.onsubmit = (e) => {
        e.preventDefault();
        confirm({ action: "upgrade", currency: "money", amount: amount.value });
      };
    } else
      form.append(
        caption(
          (globalThis.JRS_AR.text_69951e6151244cb8),
          "Upgrades are unavailable at this branch.",
        ),
      );
    split.append(form);
    $("content").append(split);
  }
  function history() {
    const table = node("table", "bank-table"),
      head = node("thead"),
      hr = node("tr");
    for (const title of [
      tr((globalThis.JRS_AR.text_1937a4fdfca8818c), "Action"),
      tr((globalThis.JRS_AR.text_8a706d30e0edb635), "Branch"),
      tr((globalThis.JRS_AR.text_1cd480f91b249766), "Amount"),
      tr((globalThis.JRS_AR.text_c3a4749caed4a328), "Status"),
      tr((globalThis.JRS_AR.text_a3a18dc9c6f19c8f), "Time"),
    ])
      hr.append(node("th", "", title));
    head.append(hr);
    table.append(head);
    const body = node("tbody");
    for (const r of S.data.history) {
      const row = node("tr"),
        statuses = {
          committed: tr((globalThis.JRS_AR.text_f1d6d15f76dadeb7), "Completed"),
          cancelled: tr((globalThis.JRS_AR.text_d87ae61bedd80466), "Cancelled"),
          reversed: tr((globalThis.JRS_AR.text_aa9ed37757e7069d), "Reversed"),
          needs_review: tr((globalThis.JRS_AR.text_b536e7cdcca8c0a8), "Needs review"),
          refund_due: tr((globalThis.JRS_AR.text_80a9674f0e556dc7), "Refund pending review"),
          prepared: tr((globalThis.JRS_AR.text_d761119224ab20c2), "Processing"),
          reserved: tr((globalThis.JRS_AR.text_d761119224ab20c2), "Processing"),
        };
      for (const value of [
        actionTitle(r.action),
        r.branch + (r.action === "transfer" ? " → " + r.destination : ""),
        rowAmount(r.amount, r.currency),
        statuses[r.status] || tr((globalThis.JRS_AR.text_0cc6a7db6080625c), "Processing"),
        new Date(Number(r.time) * 1000).toLocaleString(
          S.lang === "ar" ? "ar" : "en",
        ),
      ])
        row.append(
          node("td", r.status === "needs_review" ? "review" : "", value),
        );
      body.append(row);
    }
    table.append(body);
    $("content").append(table);
    if (!S.data.history.length)
      $("content").append(
        node(
          "p",
          "bank-empty",
          tr((globalThis.JRS_AR.text_c397ac778864ded9), "No recorded transactions yet"),
        ),
      );
  }
  function confirm(payload) {
    if (S.busy || S.uncertain) return;
    const value = Number(payload.amount);
    if (
      !Number.isFinite(value) ||
      value <= 0 ||
      value > (S.data.maxAmount || 10000000) ||
      Math.abs(value * 100 - Math.round(value * 100)) > 0.000001 ||
      (payload.action === "upgrade" && !Number.isInteger(value))
    ) {
      toast(tr(...errors.invalid_amount));
      return;
    }
    S.pending = { ...payload, amount: value };
    renderConfirm();
    $("actionDialog").showModal();
  }
  function renderConfirm() {
    const p = S.pending;
    if (!p) return;
    $("confirmTitle").textContent = actionTitle(p.action);
    $("confirmText").textContent =
      p.action === "upgrade"
        ? tr((globalThis.JRS_AR.text_e47e69c342465a28), "Buy ") +
          p.amount +
          tr((globalThis.JRS_AR.text_9ce21a6e4ac01a00), " slots for ") +
          rowAmount(p.amount * S.data.slotPrice, "money")
        : actionTitle(p.action) +
          " " +
          rowAmount(p.amount, p.currency) +
          (p.destination
            ? " → " + (S.data.branches[p.destination] || p.destination)
            : "");
    $("confirmFee").textContent =
      p.action === "transfer"
        ? tr((globalThis.JRS_AR.text_d1f7bb8df697a866), "Received: ") +
          rowAmount(
            Math.floor(p.amount * (1 - S.data.feeRate) * 100 + 0.00001) / 100,
            "money",
          )
        : tr(
            (globalThis.JRS_AR.text_76f84770239bf32b),
            "Please verify the details before continuing.",
          );
    $("cancel").textContent = tr((globalThis.JRS_AR.text_cb822418a29d2cf8), "Back");
    $("execute").textContent = S.busy
      ? tr((globalThis.JRS_AR.text_7327c822049bc4f4), "Processing…")
      : tr((globalThis.JRS_AR.text_c094165ba1ec0bc7), "Confirm transaction");
    $("execute").disabled = S.busy;
    $("cancel").disabled = S.busy;
    $("cancelX").disabled = S.busy;
  }
  $("confirmForm").onsubmit = async (e) => {
    e.preventDefault();
    if (S.busy || !S.pending) return;
    S.busy = true;
    const epoch = S.epoch;
    renderConfirm();
    try {
      const data = await post("transaction", S.pending);
      if (epoch !== S.epoch) return;
      if (data.account) applyData(data);
      $("actionDialog").close();
      S.pending = null;
      toast(tr((globalThis.JRS_AR.text_4d6cab40cfc68a92), "Transaction completed"));
    } catch (e) {
      if (epoch !== S.epoch) return;
      if (["request_timeout", "operation_review"].includes(e.code))
        S.uncertain = true;
      toast(e.message);
      $("actionDialog").close();
    } finally {
      S.busy = false;
      if (epoch === S.epoch) render();
    }
  };
  $("cancel").onclick = $("cancelX").onclick = () => {
    if (!S.busy) $("actionDialog").close();
  };
  $("actionDialog").addEventListener("cancel", (e) => {
    if (S.busy) e.preventDefault();
  });
  $("refresh").onclick = async () => {
    if (S.busy) return;
    S.busy = true;
    $("refresh").disabled = true;
    try {
      const epoch = S.epoch,
        data = await post("refresh");
      if (epoch !== S.epoch) return;
      applyData(data);
      S.uncertain = false;
      toast(tr((globalThis.JRS_AR.text_05d3f96701843883), "Balances refreshed"));
    } catch (e) {
      toast(e.message);
    } finally {
      S.busy = false;
      render();
    }
  };
  function hide() {
    S.epoch++;
    $("console").hidden = true;
    $("actionDialog").close();
    $("toast").hidden = true;
  }
  function close() {
    hide();
    fetch(`https://${GetParentResourceName()}/close`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: "{}",
    }).catch(() => {});
  }
  $("close").onclick = close;
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && !$("actionDialog").open) close();
  });
  window.addEventListener("message", (e) => {
    const m = e.data;
    if (!m || typeof m !== "object") return;
    if (m.type === "open") {
      S.epoch++;
      S.lang = m.data.language === "ar" ? "ar" : "en";
      S.page = "overview";
      S.mode = "deposit";
      S.busy = false;
      S.pending = null;
      S.uncertain = false;
      applyData(m.data);
      $("console").hidden = false;
      render();
    } else if (m.type === "close") hide();
    else if (m.type === "language") {
      const values = [
        ...document.querySelectorAll("#content input,#content select"),
      ].map((n) => [n.id, n.value]);
      S.lang = m.language === "ar" ? "ar" : "en";
      render();
      for (const [id, value] of values) {
        if ($(id)) $(id).value = value;
      }
      renderConfirm();
    }
  });
})();
