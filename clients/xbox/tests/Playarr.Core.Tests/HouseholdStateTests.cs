using System;
using Playarr.Core.Models;
using Xunit;

namespace Playarr.Core.Tests
{
    public sealed class HouseholdStateTests
    {
        [Fact]
        public void BlockFromStatus_MapsScheduleAndBudgetStates()
        {
            var schedule = new HouseholdStatus
            {
                Restricted = true,
                State = "outside_schedule",
                NextStartAt = "2026-01-01T18:00:00Z"
            };
            var scheduleBlock = HouseholdState.BlockFromStatus(schedule);
            Assert.NotNull(scheduleBlock);
            Assert.Equal(HouseholdBlockKind.OutsideSchedule, scheduleBlock!.Kind);
            Assert.Equal("schedule", scheduleBlock.ApprovalSubject);
            Assert.Equal("2026-01-01T18:00:00Z", scheduleBlock.Until);

            var budget = new HouseholdStatus
            {
                Restricted = true,
                State = "budget_exhausted",
                ResetsAt = "2026-01-02T00:00:00Z"
            };
            var budgetBlock = HouseholdState.BlockFromStatus(budget);
            Assert.NotNull(budgetBlock);
            Assert.Equal(HouseholdBlockKind.BudgetExhausted, budgetBlock!.Kind);
            Assert.Equal("budget", budgetBlock.ApprovalSubject);
            Assert.Equal("2026-01-02T00:00:00Z", budgetBlock.Until);

            Assert.Null(HouseholdState.BlockFromStatus(new HouseholdStatus { State = "allowed" }));
            Assert.Null(HouseholdState.BlockFromStatus(null));
        }

        [Fact]
        public void RemainingMinutes_UsesNearestLimitWithinLastHour()
        {
            var now = DateTimeOffset.Parse("2026-01-01T12:00:00Z");
            var underHour = new HouseholdStatus
            {
                State = "allowed",
                RemainingSeconds = 1200,
                WindowEndsAt = "2026-01-01T12:45:00Z"
            };
            Assert.Equal(20, HouseholdState.RemainingMinutes(underHour, now));

            var windowSooner = new HouseholdStatus
            {
                State = "allowed",
                RemainingSeconds = 3600,
                WindowEndsAt = "2026-01-01T12:15:00Z"
            };
            Assert.Equal(15, HouseholdState.RemainingMinutes(windowSooner, now));

            var overHour = new HouseholdStatus
            {
                State = "allowed",
                RemainingSeconds = 7200
            };
            Assert.Null(HouseholdState.RemainingMinutes(overHour, now));
        }

        [Fact]
        public void CopyHelpers_MatchSharedWording()
        {
            var schedule = new HouseholdBlockState(HouseholdBlockKind.OutsideSchedule, null);
            Assert.Equal("Not available right now", HouseholdState.Title(schedule.Kind));
            Assert.Equal("This profile can't watch at this time.", HouseholdState.Description(schedule, null));
            Assert.Equal("This profile can watch again at 18:00.", HouseholdState.Description(schedule, "18:00"));

            var budget = new HouseholdBlockState(HouseholdBlockKind.BudgetExhausted, null);
            Assert.Equal("That's all for today", HouseholdState.Title(budget.Kind));
            Assert.Equal("Today's watch time is used up.", HouseholdState.Description(budget, null));
            Assert.Equal("Today's watch time is used up. It resets at 00:00.", HouseholdState.Description(budget, "00:00"));
            Assert.Equal("12 min left", HouseholdState.RemainingLabel(12));
        }
    }
}
