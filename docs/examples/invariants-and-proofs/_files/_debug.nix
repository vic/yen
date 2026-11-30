{ yen, ... }:
{
  # Ask the fleet why a rule fired, by reference: `result.check.bad.<invariant> host` is the violation row.
  yen.queries.whyBad.answer =
    { result }:
    {
      why = result.check.why (result.check.bad.no-debug-in-prod yen.host.api);
      whyNot = result.check.whyNot (result.check.bad.no-debug-in-prod yen.host.worker);
      proof = result.check.proof (result.check.bad.unique-ip yen.host.worker);
      judge = result.check.judge (result.check.bad.no-debug-in-prod yen.host.api) (
        result.check.bad.no-debug-in-prod yen.host.worker
      );
    };

  # `yen.datalog` solves a program outside the fleet. Its relations are still refs:
  # declare them with no rules here, and give the rules to the solver.
  yen.relations.web = [ ];
  yen.relations.drained = [ ];
  yen.relations.serves = [ ];

  yen.queries.serves.answer =
    _:
    (solved: {
      servesApi = solved.model.holds (yen.relations.serves yen.host.api);
      servesWorker = solved.model.holds (yen.relations.serves yen.host.worker);
      why = yen.datalog.why solved.rules solved.model (yen.relations.serves yen.host.api);
      whyNot = yen.datalog.whyNot solved.rules solved.model (yen.relations.serves yen.host.worker);
      proof = yen.datalog.proof solved.rules solved.model solved.certificate (
        yen.relations.serves yen.host.api
      );
      judge = yen.datalog.judge solved.model (yen.relations.serves yen.host.api) (
        yen.relations.drained yen.host.api
      );
      certified = yen.datalog.verifyCertificate solved.rules solved.certificate;
      # A hand-written list names a relation by a string, so the solver refuses it.
      refused =
        map (e: e.code)
          (yen.datalog.solveProgram
            [ ]
            [
              [
                "web"
                "api"
              ]
            ]
          ).errors;
    })
      (
        yen.datalog.solveProgram
          [
            (
              { X }:
              {
                head = yen.relations.serves X;
                pos = [ (yen.relations.web X) ];
                neg = [ (yen.relations.drained X) ];
              }
            )
          ]
          [
            (yen.relations.web yen.host.api)
            (yen.relations.web yen.host.worker)
            (yen.relations.drained yen.host.worker)
          ]
      );
}
