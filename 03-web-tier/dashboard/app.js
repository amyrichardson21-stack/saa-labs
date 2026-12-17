// My load balancer dashboard
// Written by Amy, while learning JavaScript.
//
// The web page has an empty box: <div id="dashboard"></div>
// Every server also answers the address /whoami with a little JSON message like:
//   {"instance": "i-0abc123...", "az": "us-east-2a"}
//
// Goal: ask /whoami once a second, count which server answered, and show the
// counts in the dashboard box. When a server dies, it should stop counting up.
//
// Test it for free on your Mac first:  python3 practice-server.py
// then open http://localhost:8000. Save this file and refresh to see changes.
// To see errors: in Chrome, View > Developer > JavaScript Console.
//
// Delete each hint comment once you've written that step, if you like.


// ---------- Step 1: find the dashboard box and write in it ----------
// Make a variable called box that holds the element with the id "dashboard".
// Then set its text to "Dashboard starting..." and refresh the page to check.
// Look up: const, document.getElementById, textContent
const box = document.getElementById("dashboard");
box.textContent = "Dashboard starting...";
// ---------- Step 2: ask the server who it is ----------
// Write an async function called check. Inside it:
//   - fetch "/whoami" and wait for the answer (await)
//   - turn the answer into an object with .json() (await again)
//   - console.log the object so you can see it in the JavaScript Console
// Call check() once at the bottom of the file to try it.
// Look up: async function, fetch, await, response.json(), console.log
const counts = {};
const zones = {};
async function check() { 
 const response = await fetch("/whoami");
 const data = await response.json();
 console.log(data);
   if (counts[data.instance] === undefined) {
    counts[data.instance] = 0;
   }
   counts[data.instance] = counts[data.instance] + 1;
   zones[data.instance] = data.az;
   console.log(counts);
   let text = "";
   for (const id in counts) {
    text = text + `${id} (${zones[id]}): ${counts[id]} answers\n`;
   }
   box.innerText = text;
}

// ---------- Step 3: do it every second ----------
// Instead of calling check() once, make it run every 1000 milliseconds.
// Look up: setInterval
setInterval(check, 1000);

// ---------- Step 4: count the answers ----------
// Above your function, make an empty object called counts: {}
// Each time check() gets an answer, add 1 to counts[instance]
// (if that instance isn't in counts yet, start it at 1).
// Look up: objects, square bracket notation, if, undefined


// ---------- Step 5: show the counts on the page ----------
// After counting, build some text from counts and put it in the box,
// one line per server, like:  i-0abc123... (us-east-2a): 14 answers
// Tip: you'll want to remember each instance's AZ too.
// Look up: for...in, template literals (backticks), innerHTML or textContent


// ---------- Bonus: spot dead servers ----------
// Remember the time each server last answered (Date.now()).
// If a server hasn't answered for 10 seconds, show it as "gone".
