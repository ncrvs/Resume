const $ = selector => document.querySelector(selector);
const paths = {
  logo: "M3 15v-4a9 9 0 0 1 18 0v5a4 4 0 0 1-4 4h-5 M3 11h4v6H5a2 2 0 0 1-2-2z M21 11h-4v6h3",
  flag: "M5 21V4c6-5 8 4 15 0v11c-7 4-9-5-15 0",
  plus: "M12 5v14M5 12h14",
  search: "M18 10a8 8 0 1 1-16 0 8 8 0 1 1 16 0 M16 16l6 6",
  refresh: "M20 9a9 9 0 1 0 0 7 M20 3v6h-6",
  key: "M15 8a6 6 0 1 1 0 .1 M15 8h7v4m-4-4v3"
};
function icon(name) {
  return '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="' + paths[name] + '"/></svg>';
}
document.querySelectorAll("[data-icon]").forEach(node => node.innerHTML = icon(node.dataset.icon));

const statuses = {open:"Открыта", in_progress:"В работе", resolved:"Решена", closed:"Закрыта"};
const labels = {all:"Все заявки", open:"Открытые", in_progress:"В работе", resolved:"Решённые", closed:"Закрытые"};
const priorities = {low:"Низкий", medium:"Средний", high:"Высокий", critical:"Критический"};
const colors = ["#84928d","#5983aa","#da7a19","#cb4031"];
const samples = [
  ["Не подключается VPN","Анна Смирнова","NB-024","open","high"],
  ["Нет доступа к сетевой папке","Алексей Волков","PC-118","in_progress","medium","Иван Орлов"],
  ["Не печатает принтер в бухгалтерии","Мария Петрова","PRN-03","in_progress","high","Анна Белова"],
  ["Сброс пароля от почты","Павел Соколов","NB-062","resolved","low","Денис Ким"],
  ["Недоступен сервер 1С","Ольга Морозова","SRV-01","open","critical"],
  ["Установка офисного пакета","Ирина Лебедева","PC-092","closed","medium","Анна Белова"],
  ["Замена монитора","Игорь Павлов","PC-022","resolved","low"],
  ["Не запускается Outlook","Елена Миронова","PC-047","resolved","medium","Иван Орлов"],
  ["Пропадает связь по Wi-Fi","Вера Белых","NB-017","in_progress","high","Денис Ким"],
  ["Настройка рабочего места","Владимир Юдин","PC-079","open","low","Иван Орлов"],
  ["Запрос доступа к календарю","Юлия Лукина","NB-105","in_progress","low","Анна Белова"],
  ["Ошибка при входе в CRM","Виктор Антонов","PC-015","resolved","medium","Денис Ким"]
];
function seed() {
  return samples.map(([issue,requester,device,status,priority,assignee=null], index) => {
    const created_at = new Date(Date.now() - (index * 173 + 12)*60000).toISOString();
    return {issue, requester, device, status, priority, assignee, created_at, id:1048-index};
  });
}
let tickets = [], key = "", role = "demo", page = 0, timer;
const size = 8;
const modal = $("#modal"), editor = $("#editor");
const escapeText = text => String(text).replaceAll("&","&amp;").replaceAll("<","&lt;").replaceAll(">","&gt;").replaceAll('"',"&quot;");
const date = value => new Date(value).toLocaleString("ru-RU",{day:"2-digit",month:"short",hour:"2-digit",minute:"2-digit"});
const options = items => Object.entries(items).map(([id,label]) => '<option value="'+id+'">'+label+'</option>').join("");
let filter = "", selected = null;
const wide = matchMedia("(min-width: 960px)");
$("#level").innerHTML = '<option value="">Все приоритеты</option>'+options(priorities);

function notify(message) {
  $("#toast").textContent = message;
  $("#toast").hidden = false;
  clearTimeout(timer);
  timer = setTimeout(() => $("#toast").hidden = true, 3800);
}

async function api(path, token, method="GET", body) {
  const response = await fetch(path, {
    method, cache:"no-store", headers:{"X-API-Key":token,"Content-Type":"application/json"},
    body:JSON.stringify(body)
  });
  const errors = {401:"Проверьте ключ доступа",403:"Доступно только чтение",422:"Проверьте заполнение полей"};
  if (!response.ok) throw Error(errors[response.status] || "Ошибка сервиса. Обновите список.");
  return response.json();
}

async function load(token) {
  if (!token) return JSON.parse(localStorage.getItem("desk-demo")) || seed();
  const result = [];
  while (true) {
    const batch = await api("/tickets?limit=100&offset="+result.length,token);
    result.push(...batch);
    if (batch.length < 100) return result;
  }
}
function reset() {
  $("#search").value = $("#level").value = filter = "";
  page = 0;
}
function row(ticket) {
  const level = Object.keys(priorities).indexOf(ticket.priority);
  return `<button class="ticket" data-id="${ticket.id}" aria-pressed="${selected===ticket.id}">
    <span class="subject">${escapeText(ticket.issue)}</span>
    <time>${date(ticket.created_at)}</time>
    <span class="info"><code>#${ticket.id}</code><span class="badge ${ticket.status}">${statuses[ticket.status]}</span>
    <span class="requester">${escapeText(ticket.requester)}</span></span>
    <span class="flag" style="--flag:${colors[level]}">${icon("flag")}${priorities[ticket.priority]}</span>
  </button>`;
}
function render() {
  const status = filter, priority = $("#level").value;
  const query = $("#search").value.trim().toLowerCase();
  const counts = {all:tickets.length,open:0,in_progress:0,resolved:0,closed:0};
  tickets.forEach(t => counts[t.status]++);
  $("#nav").innerHTML = Object.keys(labels).map(id =>
    `<button data-status="${id}" aria-pressed="${id===(status||"all")}">${id==="all"?"Все":labels[id]}<em>${counts[id]}</em></button>`).join("");
  const list = tickets.filter(t => (!status || t.status===status) && (!priority || t.priority===priority)
    && ["#"+t.id,t.requester,t.device,t.assignee,t.issue].join(" ").toLowerCase().includes(query));
  page = Math.max(0, Math.min(page, Math.ceil(list.length/size)-1));
  const start = page*size;
  const visible = list.slice(start,start+size);
  $("#rows").innerHTML = visible.map(row).join("") ||
    '<p class="empty">'+(tickets.length?"По этим условиям заявок нет. <button id=clear>Сбросить фильтры</button>":"Заявок пока нет")+'</p>';
  if ($("#clear")) $("#clear").onclick = () => {reset(); render();};
  $("#count").textContent = list.length ? (start+1)+"-"+Math.min(start+size,list.length)+" из "+list.length : "0 заявок";
  $("#prev").disabled = page===0;
  $("#next").disabled = start+size>=list.length;
  $("#page").textContent = page+1;
  $("#create").hidden = role==="reader";
  $("#account").textContent = key?"Выйти в демо":"Войти по ключу";
  $("#role").textContent = {demo:"Демо-режим",operator:"Оператор",reader:"Наблюдатель"}[role];
  if (wide.matches && !modal.matches(":modal")) {
    const current = visible.find(t => t.id===selected) || visible[0];
    if (current && (current.id!==selected || !modal.open)) openTicket(current);
    if (!current) {
      selected = null;
      modal.close();
    }
  }
}
function dialog(title, html, action, dock=false) {
  if (modal.open && !dock) modal.close();
  $("h2").textContent = title;
  $("#error").textContent = "";
  editor.innerHTML = html;
  editor.onsubmit = async event => {
    event.preventDefault();
    const button = editor.querySelector("button");
    if (!button) return;
    const original = button.textContent;
    $("section").inert = $("header").inert = true;
    button.disabled = true;
    button.textContent = "Подождите…";
    $(".x").disabled = true;
    modal.oncancel = e => e.preventDefault();
    try {
      await action(Object.fromEntries(new FormData(editor)));
      modal.close();
      render();
    } catch (error) {
      $("#error").textContent = error.message;
    } finally {
      button.textContent = original;
      button.disabled = false;
      $("section").inert = $("header").inert = false;
      $(".x").disabled = false;
      modal.oncancel = null;
    }
  };
  if (dock && wide.matches) {
    if (!modal.open) modal.setAttribute("open","");
  } else modal.showModal();
}
$(".x").onclick = () => modal.close();
modal.onclose = () => {
  if (modal.open) return;
  editor.replaceChildren();
  selected = null;
  render();
};
wide.onchange = () => {
  if (modal.open && !modal.matches(":modal")) modal.close();
  render();
};
$("#login").onclick = () => {
  if (key) {
    modal.close();
    selected = null;
    key = "";
    role = "demo";
    tickets = JSON.parse(localStorage.getItem("desk-demo")) || seed();
    reset();
    return render();
  }
  dialog("Вход в HelpDesk", '<label>Ключ доступа<input type="password" name="token" required autocomplete="off"></label><button class="primary">Войти</button>', async ({token}) => {
    const user = await api("/me",token.trim());
    tickets = await load(token.trim());
    key = token.trim();
    role = user.role;
    reset();
  });
};
async function save(fields, previous) {
  const now = new Date().toISOString();
  let ticket;
  if (key) {
    ticket = previous ? await api("/tickets/"+previous.id,key,"PATCH",fields) : await api("/tickets",key,"POST",fields);
  } else {
    ticket = {...(previous || {id:tickets[0].id+1,created_at:now,status:"open",assignee:null}), ...fields};
    ticket.events = [...events(previous),{recorded_at:now,after_state:{...fields,status:ticket.status,priority:ticket.priority,assignee:ticket.assignee}}];
  }
  const next = previous ? tickets.map(t => t.id===ticket.id?ticket:t) : [ticket,...tickets];
  if (!key) localStorage.setItem("desk-demo", JSON.stringify(next));
  tickets = next;
  if (!previous) reset();
  selected = ticket.id;
  notify("Заявка #"+ticket.id+(previous?" обновлена":" создана")+(key?"":" в демо"));
}
function events(ticket) {
  if (!ticket) return [];
  return ticket.events || [{recorded_at:ticket.created_at,after_state:ticket}];
}
const priorityField = '<label>Приоритет<select name="priority">'+options(priorities)+'</select></label>';
$("#create").onclick = () => {
  dialog(key?"Новая заявка":"Новая заявка · Демо",`
    <label>Имя сотрудника<input name="requester" required minlength="2" maxlength="100"></label>
    <label>Устройство<input name="device" placeholder="Например, PC-024" required minlength="2" maxlength="64"></label>
    <label>Описание проблемы<textarea name="issue" required minlength="5" maxlength="2000"></textarea></label>
    ${priorityField}<button class="primary">Создать заявку</button>`, data => {
      for (const field of ["requester","device","issue"]) {
        data[field] = data[field].trim();
        if (data[field].length < (field==="issue"?5:2)) throw Error("Заполните все поля");
      }
      return save(data);
    });
  editor.elements.priority.value = "medium";
};
$("#rows").onclick = event => {
  const id = Number(event.target.closest(".ticket")?.dataset.id);
  const ticket = tickets.find(t => t.id===id);
  if (ticket) openTicket(ticket);
};
function openTicket(ticket) {
  const id = ticket.id;
  selected = id;
  modal.scrollTop = 0;
  document.querySelectorAll(".ticket").forEach(row => row.setAttribute("aria-pressed", Number(row.dataset.id)===id));
  dialog("Заявка #"+id,`
    <strong class="issue">${escapeText(ticket.issue)}</strong>
    <div class="metadata"><span>Заявитель</span><b>${escapeText(ticket.requester)}</b>
    <span>Устройство</span><code>${escapeText(ticket.device)}</code>
    <span>Создана</span><time>${date(ticket.created_at)}</time></div>
    <label>Статус<select name="status">${options(statuses)}</select></label>
    ${priorityField}
    <label>Исполнитель<input name="assignee" placeholder="Не назначен" minlength="2" maxlength="100"></label>
    <details open><summary>История изменений</summary><div>Загрузка...</div></details>
    ${role==="reader"?"":'<button class="primary">Сохранить изменения</button>'}`, data => {
      data.assignee = data.assignee.trim() || null;
      if (data.assignee?.length===1) throw Error("Введите имя исполнителя");
      for (const field of Object.keys(data)) if (data[field]===ticket[field]) delete data[field];
      if (Object.keys(data).length) return save(data,ticket);
    }, true);
  for (const field of ["status","priority","assignee"]) {
    editor.elements[field].value = ticket[field] || "";
    editor.elements[field].disabled = role==="reader";
  }
  const history = $("details div");
  const source = key ? api("/tickets/"+id+"/history",key) : Promise.resolve(events(ticket));
  source.then(records => {
    history.innerHTML = records.map(({recorded_at,after_state:t}) =>
      `<p>${date(recorded_at)} · ${statuses[t.status]} · ${priorities[t.priority]} · ${escapeText(t.assignee || "Не назначен")}</p>`).join("");
  }).catch(error => history.textContent = error.message);
};
$("#nav").onclick = event => {
  const button = event.target.closest("button");
  if (!button) return;
  reset();
  filter = button.dataset.status==="all"?"":button.dataset.status;
  render();
};
for (const node of document.querySelectorAll(".tools input,.tools select")) node.oninput = () => {page=0; render();};
$("#prev").onclick = () => {page--; render();};
$("#next").onclick = () => {page++; render();};
$("#refresh").onclick = async () => {
  const token = key;
  $("#refresh").disabled = true;
  try {
    const data = await load(token);
    if (token!==key) return;
    selected = null;
    tickets = data;
    render();
    notify("Список обновлён");
  } catch (error) { notify(error.message); }
  finally { $("#refresh").disabled = false; }
};
tickets = JSON.parse(localStorage.getItem("desk-demo")) || seed();
render();
