# SQL words for one Datalog rule body. `from` rows join on shared variables, `where` filters them,
# `notExists` negates rows, and `select` names the produced row (relation `head`, invariant `bad`, `at.rule` `scope`).
# Unknown words fail at the call, so a misspelled `wehre` is never dropped in silence.
_: {
  sql =
    {
      select ? null,
      from ? [ ],
      where ? [ ],
      notExists ? [ ],
    }:
    {
      pos = from;
      when = where;
      neg = notExists;
    }
    // (
      if select == null then
        { }
      else
        {
          head = select;
          bad = select;
          scope = select;
        }
    );
}
