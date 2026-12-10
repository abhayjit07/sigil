# Platform sync, 3 December

- The migration of the billing service to the new cluster finished on Monday; error rates are back to baseline.
- Cold-start latency on the search API is still 2.4 s at p95. Priya thinks most of it is loading the synonym dictionary.
- We agreed to cache the synonym dictionary in Redis and to measure again next week.
- The on-call rotation moves to weekly shifts from January. Marco will publish the new calendar.
- Budget for the load-testing tool was approved for one quarter as a trial.
- Open question: whether to keep the old cluster as a warm standby until February.
