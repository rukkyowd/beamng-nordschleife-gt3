extensions.load('gt3SurfaceSurvey')
assert(gt3SurfaceSurvey,'Survey extension unavailable')
return jsonEncode(gt3SurfaceSurvey.start('/temp/gt3_surface_model/barrier_survey_input.json',
  '/temp/gt3_surface_model/barriers.jsonl'))
