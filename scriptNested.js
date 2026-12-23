// scriptNested.js
const mainIndex = localStorage.getItem("selectedTransactionIndex");
const transactions = JSON.parse(localStorage.getItem("mainTransactions")) || [];
const mainTransaction = transactions[mainIndex];
if (!mainTransaction) {
  alert("Main transaction not found. Please go back and select one.");
  window.location.replace("index.html");
  throw new Error("Main transaction not found"); // stop running the rest of the script
}
const nestedList = document.getElementById("nestedList");
const formContainer = document.getElementById("addFormContainer");
const detailsDiv = document.getElementById("mainTransactionDetails");

// Escape user text before inserting into HTML (prevents broken layout / XSS)
function escapeHtml(str) {
  return String(str ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}
// Convert ISO (UTC) string to local "YYYY-MM-DDTHH:mm" for datetime-local inputs
function toLocalInputValue(iso) {
  if (!iso) return '';
  const d = new Date(iso);
  if (isNaN(d)) return '';
  return new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 16);
}
// Safe save: shows an error instead of failing silently when storage is full
function saveData() {
  try {
    localStorage.setItem("mainTransactions", JSON.stringify(transactions));
    return true;
  } catch (err) {
    alert("Storage is full! Could not save. Try a smaller image or remove old images.");
    return false;
  }
}
// Shrink images before storing them, so localStorage doesn't fill up quickly
function compressImage(file, maxSize = 800, quality = 0.7) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = reject;
    reader.onload = (e) => {
      const img = new Image();
      img.onerror = reject;
      img.onload = () => {
        const scale = Math.min(1, maxSize / Math.max(img.width, img.height));
        const canvas = document.createElement("canvas");
        canvas.width = Math.round(img.width * scale);
        canvas.height = Math.round(img.height * scale);
        canvas.getContext("2d").drawImage(img, 0, 0, canvas.width, canvas.height);
        resolve(canvas.toDataURL("image/jpeg", quality));
      };
      img.src = e.target.result;
    };
    reader.readAsDataURL(file);
  });
}

function getCreditSum() {
  return (mainTransaction.nestedTransactions || [])
    .filter(t => t.type === "credit")
    .reduce((sum, curr) => sum + parseFloat(curr.amount), 0);
}
function getDebitSum() {
  return (mainTransaction.nestedTransactions || [])
    .filter(t => t.type === "debit")
    .reduce((sum, curr) => sum + parseFloat(curr.amount), 0);
}
function getBalance() {
  const credit = getCreditSum();
  const debit = getDebitSum();
  return mainTransaction.amount + credit - debit;
}
function formatDateTime(isoString) {
  const d = new Date(isoString);
  const day = String(d.getDate()).padStart(2, '0');
  const month = String(d.getMonth() + 1).padStart(2, '0');
  const year = d.getFullYear();
  let hours = d.getHours();
  const minutes = String(d.getMinutes()).padStart(2, '0');
  const ampm = hours >= 12 ? 'PM' : 'AM';
  hours = hours % 12 || 12;
  return {
    date: `${day}/${month}/${year}`,
    time: `${hours}:${minutes} ${ampm}`
  };
}
function updateMainHeader() {
  const creditSum = getCreditSum();
  const debitSum = getDebitSum();
  const balance = getBalance();
  const balanceClass = balance >= 0 ? 'green' : 'red';
  detailsDiv.innerHTML = `
    <span style="color:black">${escapeHtml(mainTransaction.title)}</span>
    <span>Amount: ₹${mainTransaction.amount.toFixed(2)}</span>
    <span class="green">Credit: ₹${creditSum.toFixed(2)}</span>
    <span class="red">Debit: ₹${debitSum.toFixed(2)}</span>
    <span class="${balanceClass}">Balance: ₹${balance.toFixed(2)}</span>
  `;
}
function renderNestedTransactions() {
  nestedList.innerHTML = "";
  (mainTransaction.nestedTransactions || []).forEach((t, i) => {
    const { date, time } = formatDateTime(t.dateTime);
    const cssClass = t.type === 'credit' ? 'credit' : 'debit';
    const div = document.createElement("div");
    div.className = `nested ${cssClass}`;
    div.innerHTML = `
    <table>
      <tr>
        <td class="three-dots" onclick="toggleDropdown(event, ${i})">&#8942;</td>
        <td class="dropdown" id="dropdown-${i}">
          <button onclick="editTransaction(event, ${i})">Edit</button>
          <button onclick="deleteTransaction(event, ${i})">Delete</button>
        </td>
      </tr>
      <tr>
        <td colspan="2" class="title nowrap">${escapeHtml(t.title)}</td>
        <td rowspan="3">${t.image ? `<img src="${escapeHtml(t.image)}" alt="img">` : ""}</td>
      </tr>
      <tr>
        <td class="note">Note: ${escapeHtml(t.note)}</td>
        <td style="font-weight:bold;">${t.type.charAt(0).toUpperCase() + t.type.slice(1)}: ₹${parseFloat(t.amount).toFixed(2)}</td>
      </tr>
      <tr>
        <td colspan="2" class="date-time">Date: ${date} - ${time}</td>
      </tr>
    </table>
    `;
    nestedList.appendChild(div);
  });
  updateMainHeader();
}
function toggleDropdown(e, index) {
  e.stopPropagation();
  const dropdown = document.getElementById(`dropdown-${index}`);
  const isOpen = dropdown.style.display === 'block';
  document.querySelectorAll('.dropdown').forEach(d => d.style.display = 'none');
  dropdown.style.display = isOpen ? 'none' : 'block';
}
document.addEventListener('click', () => {
  document.querySelectorAll('.dropdown').forEach(d => d.style.display = 'none');
});
function showForm(index = null) {
  const t = index !== null ? mainTransaction.nestedTransactions[index] : {};
  formContainer.innerHTML = `
  <div class="form-layer">
    <div></div>
    <div class="form-outline">
      <div class="form-section">
        <input type="text" id="title" placeholder="Title" value="${escapeHtml(t.title)}" />
        <input type="number" id="amount" placeholder="Amount" value="${escapeHtml(t.amount)}" />
        <input type="text" id="note" placeholder="Note" value="${escapeHtml(t.note)}" />
        <input type="datetime-local" id="dateTime" value="${toLocalInputValue(t.dateTime)}" />
        <select id="type" style="width: 100%;">
          <option value="debit" ${!t.type || t.type === "debit" ? "selected" : ""}>Debit</option>
          <option value="credit" ${t.type === "credit" ? "selected" : ""}>Credit</option>
        </select>
        <input type="file" id="image" accept="image/*" />
        <div class="form-actions">
          <button class="save-btn" onclick="saveNested(${index})">Save</button>
          <button class="cancel-btn" onclick="formContainer.innerHTML=''">Cancel</button>
        </div>
      </div>
    </div>
    <div></div>
  </div>
  `;
}
async function saveNested(index) {
  const title = document.getElementById("title").value.trim();
  const amount = parseFloat(document.getElementById("amount").value);
  const note = document.getElementById("note").value.trim();
  const dateTimeInput = document.getElementById("dateTime").value;
  const type = document.getElementById("type").value;
  const imageInput = document.getElementById("image");
  if (!title || isNaN(amount)) return alert("Fill all required fields.");
  const dateTime = dateTimeInput ? new Date(dateTimeInput).toISOString() : new Date().toISOString();

  let image = index !== null && mainTransaction.nestedTransactions[index]
    ? mainTransaction.nestedTransactions[index].image || ""
    : "";
  if (imageInput.files.length > 0) {
    try {
      image = await compressImage(imageInput.files[0]);
    } catch (err) {
      return alert("Could not read the selected image.");
    }
  }

  const nestedTx = { title, amount, note, dateTime, type, image };
  if (!mainTransaction.nestedTransactions) mainTransaction.nestedTransactions = [];
  const previous = index !== null ? mainTransaction.nestedTransactions[index] : null;
  if (index !== null) {
    mainTransaction.nestedTransactions[index] = nestedTx;
  } else {
    mainTransaction.nestedTransactions.push(nestedTx);
  }
  if (!saveData()) {
    // revert in-memory change if it couldn't be stored
    if (index !== null) mainTransaction.nestedTransactions[index] = previous;
    else mainTransaction.nestedTransactions.pop();
    return;
  }
  formContainer.innerHTML = "";
  renderNestedTransactions();
}
function editTransaction(e, index) {
  e.stopPropagation();
  document.querySelectorAll('.dropdown').forEach(d => d.style.display = 'none');
  showForm(index);
}
function deleteTransaction(e, index) {
  e.stopPropagation();
  if (confirm('Delete this transaction?')) {
    mainTransaction.nestedTransactions.splice(index, 1);
    saveData();
    renderNestedTransactions();
  }
}
document.getElementById("addBtn").addEventListener("click", () => showForm());
renderNestedTransactions();
