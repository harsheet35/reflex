const get = id => document.getElementById(id)
const steps = [
  ['Move #42 to Review?', 'Preview only. No changes yet.', 'Change to Done'],
  ['Actually, make it Done.', 'Still in Inbox until you confirm.', 'Confirm move'],
  ['Verified in Done.', 'One move recorded.', 'Preview undo'],
  ['Return #42 to Inbox?', 'Check the reverse move.', 'Confirm undo'],
  ['Back in Inbox.', 'The move and undo are recorded.', 'Replay demo']
]
let index = 0
get('step').onclick = () => {
  index = (index + 1) % steps.length
  const [state, note, action] = steps[index]
  get('board').src = get('zoom').href = 'media/board' + (index + 1) + '.png'
  get('board').alt = state + ' ' + note
  get('state').textContent = state
  get('note').textContent = note
  get('count').textContent = '0' + (index + 1) + ' / 05'
  get('step').textContent = action
}
get('play').onclick = () => document.querySelector('video').play().catch(() => {})
const data = [[[2.47,'11/12'],[7.97,'8/12']],[[1.97,'6/6'],[5.36,'6/6']],[[2.85,'5/6'],[10.34,'2/6']]]
const filters = document.querySelectorAll('.tabs button')
filters.forEach((button,i) => button.onclick = () => {
  filters.forEach(tab => tab.setAttribute('aria-pressed',tab === button))
  document.querySelectorAll('.result').forEach((row,j) => {
    const [seconds,hits] = data[i][j]
    row.querySelector('i').style.width = seconds / 11 * 100 + '%'
    row.querySelector('b').textContent = seconds.toFixed(2) + ' s'
    row.querySelector('span').textContent = hits + ' hits'
  })
})
for(let i = 0; i < 88; i++){
  const path = document.createElementNS('http://www.w3.org/2000/svg','path')
  path.setAttribute('d', 'M-90 '+(590+4*i)+' C260 '+(250-6*i)+' 550 '+(1050-9*i)+' 850 '+(140-4*i))
  get('wave').append(path)
}
