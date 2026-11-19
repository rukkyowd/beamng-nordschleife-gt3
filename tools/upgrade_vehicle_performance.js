const fs = require('fs');

function upgradeTires(file) {
  let content = fs.readFileSync(file, 'utf8');
  content = content.replace(/\{"frictionCoef":1\}/g, '{"frictionCoef":1.45}');
  content = content.replace(/\{"slidingFrictionCoef":0\.84\}/g, '{"slidingFrictionCoef":1.30}');
  content = content.replace(/\{"noLoadCoef":1\.93\}/g, '{"noLoadCoef":2.40}');
  content = content.replace(/\{"fullLoadCoef":0\.92\}/g, '{"fullLoadCoef":1.40}');
  fs.writeFileSync(file, content, 'utf8');
  console.log('Upgraded grip in:', file);
}

// 1. Upgrade front and rear GT3 tires
upgradeTires('C:/Users/Paul/AppData/Local/BeamNG/BeamNG.drive/current/mods/unpacked/scintilla_gt3/vehicles/common/tires_F_gt3.jbeam');
upgradeTires('C:/Users/Paul/AppData/Local/BeamNG/BeamNG.drive/current/mods/unpacked/scintilla_gt3/vehicles/common/tires_R_gt3.jbeam');

// 2. Upgrade rear wing downforce
const wingFile = 'C:/Users/Paul/AppData/Local/BeamNG/BeamNG.drive/current/mods/unpacked/scintilla_gt3/vehicles/scintilla/bodywork/scintilla_wing_gt3.jbeam';
let wingContent = fs.readFileSync(wingFile, 'utf8');
wingContent = wingContent.replace(/"liftCoef":212\.759/g, '"liftCoef":295.0');
wingContent = wingContent.replace(/"liftCoef":78\.3849/g, '"liftCoef":115.0');
fs.writeFileSync(wingFile, wingContent, 'utf8');
console.log('Upgraded rear wing downforce in:', wingFile);

// 3. Upgrade front splitter downforce
const lipFile = 'C:/Users/Paul/AppData/Local/BeamNG/BeamNG.drive/current/mods/unpacked/scintilla_gt3/vehicles/scintilla/bodywork/scintilla_lip_F_gt3.jbeam';
let lipContent = fs.readFileSync(lipFile, 'utf8');
lipContent = lipContent.replace(/"liftCoef":12\.772/g, '"liftCoef":22.5');
lipContent = lipContent.replace(/"liftCoef":7\.4503/g, '"liftCoef":14.0');
fs.writeFileSync(lipFile, lipContent, 'utf8');
console.log('Upgraded front splitter downforce in:', lipFile);
