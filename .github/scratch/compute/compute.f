C     TEMPORARY, on a scratch branch only: two routines of the toolkit
C     called natively as Program.cs calls their translation.
      PROGRAM COMPUT
      IMPLICIT NONE
      DOUBLE PRECISION X, C0, C1, C2, C3, S, GM, PV(6), DT, PP(6)
      DOUBLE PRECISION BEST, T
      INTEGER*8 T0, T1, RATE
      INTEGER I, R, K, CALLS
      INTEGER N, M
      PARAMETER (N = 20000000, M = 2000000)
      DATA PV / 7000D0, 0D0, 0D0, 0D0, 7.5D0, 0D0 /
      GM = 398600.4418D0
      CALL SYSTEM_CLOCK(COUNT_RATE = RATE)
      DO K = 1, 4
        BEST = 1D30
        DO R = 1, 6
          S = 0D0
          CALL SYSTEM_CLOCK(T0)
          IF (K .EQ. 1) THEN
            DO I = 0, N-1
              X = -1D0 + 2D0*DBLE(MOD(I,1000))/1000D0
              CALL STMP03(X, C0, C1, C2, C3)
              S = S + C0 + C1 + C2 + C3
            END DO
          ELSE IF (K .EQ. 2) THEN
            DO I = 0, N-1
              X = 1.5D0 + DBLE(MOD(I,1000))*0.01D0
              CALL STMP03(X, C0, C1, C2, C3)
              S = S + C0 + C1 + C2 + C3
            END DO
          ELSE IF (K .EQ. 3) THEN
            DO I = 0, N-1
              X = -1.5D0 - DBLE(MOD(I,1000))*0.01D0
              CALL STMP03(X, C0, C1, C2, C3)
              S = S + C0 + C1 + C2 + C3
            END DO
          ELSE
            DO I = 0, M-1
              DT = 10D0 + DBLE(MOD(I,1000))*5D0
              CALL PROP2B(GM, PV, DT, PP)
              S = S + PP(1) + PP(5)
            END DO
          END IF
          CALL SYSTEM_CLOCK(T1)
          T = DBLE(T1 - T0)/DBLE(RATE)
          IF (T .LT. BEST) BEST = T
        END DO
        CALLS = N
        IF (K .EQ. 4) CALLS = M
        WRITE (*,'(A,I1,A,F10.2,A,ES24.16)') 'case ', K, ': ',
     .    BEST*1D9/DBLE(CALLS), ' ns a call, sum ', S
      END DO
      END
