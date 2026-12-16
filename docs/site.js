const get = id => document.getElementById(id)
const steps = [
  ['zen0','18 issues in Zen','Filter the sample tracker.','Mobile only'],
  ['zen1','12 mobile issues','Narrow the list to checkout.','Checkout'],
  ['zen2','7 checkout issues','Which ones block launch?','Blockers'],
  ['zen3','2 blockers remain','Check the launch brief.','Review files'],
  ['before','3 files selected in Finder','One estimate is outdated.','Skip estimate'],
  ['drift','Preview canceled','Nothing opened.','Review pair'],
  ['selection','2 files ready','Preview and TextEdit.','Open both'],
  ['pdf','Both files verified','1.071 s in this test run.','Add decision'],
  ['append','Review your note','TextEdit will append one line.','Insert text'],
  ['after','Decision verified','You control when to save.','Replay']
]
let index = 0
function advance(direction) {
  index = (index + direction) % steps.length
  const [file, state, note, action] = steps[index]
  get('board').src = get('zoom').href = 'media/' + file + '.png'
  get('board').alt = state + '. ' + note
  get('state').textContent = state
  get('note').textContent = note
  get('count').textContent = String(index + 1).padStart(2,'0') + ' / 10'
  get('back').disabled = index === 0
  get('step').textContent = action
}
get('step').onclick = () => advance(1)
get('back').onclick = () => advance(-1)
get('play').onclick = () => document.querySelector('video').play().catch(() => {})
for(let i = 0; i < 88; i++){
  const path = document.createElementNS('http://www.w3.org/2000/svg','path')
  path.setAttribute('d', 'M-90 '+(590+4*i)+' C260 '+(250-6*i)+' 550 '+(1050-9*i)+' 850 '+(140-4*i))
  get('wave').append(path)
}
