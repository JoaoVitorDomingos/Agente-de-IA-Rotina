const item = $input.first().json;

const output = item.output;
const memory = output?.memory_write;

const dates = $('Cálculo das Datas').first().json;

if (!memory) {
  throw new Error('memory_write não encontrado na saída do AI Agent.');
}

if (!dates.startDate || !dates.endDate) {
  throw new Error('Datas da semana não encontradas.');
}

if (!Array.isArray(memory.week_gaps)) {
  throw new Error('memory_write.week_gaps deve ser um array.');
}

if (!Array.isArray(memory.traits)) {
  throw new Error('memory_write.traits deve ser um array.');
}

if (!memory.resume || !memory.action_plan) {
  throw new Error('Resumo ou plano de ação ausente.');
}

const p_data = {
  week_start: dates.startDate,
  week_end: dates.endDate,
  resume: memory.resume,
  action_plan: memory.action_plan,
  week_gaps: memory.week_gaps,
  traits: memory.traits
};

return [
  {
    json: {
      p_data
    }
  }
];